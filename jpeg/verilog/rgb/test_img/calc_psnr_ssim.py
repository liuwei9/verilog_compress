#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
批量计算 JPEG 压缩测试结果的大小 / 压缩率 / PSNR / SSIM。

用法：
    python calc_psnr_ssim.py ./img

说明：
    - 目录中放一张 BMP/PNG 原图和若干不同 quality 的 JPEG，脚本自动识别
    - PSNR 按 RGB 三通道整体 MSE 计算；SSIM 为 RGB 三通道分别计算后取平均
    - 兼容手动停止仿真导致的不完整 JPEG（尾部缺失按解码器填充区域参与计算，
      指标会偏低，建议仿真跑完整后再评估）
"""

import argparse
import os
import re
import sys
import unicodedata

import numpy as np
from PIL import Image, ImageFile
from skimage.metrics import structural_similarity

# 容错读取不完整的 JPEG（仿真中途停止、缺少 EOI 的情况）
ImageFile.LOAD_TRUNCATED_IMAGES = True


def disp_width(s):
    """字符串的显示宽度：中文等全角字符按 2 计，解决 cmd 下中英文混排对齐。"""
    w = 0
    for ch in s:
        w += 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1
    return w


def pad_right(s, width):
    return s + " " * max(0, width - disp_width(s))


def pad_left(s, width):
    return " " * max(0, width - disp_width(s)) + s


def load_rgb(path):
    """读取图片并转为 RGB uint8 数组。"""
    with Image.open(path) as im:
        im = im.convert("RGB")
        return np.asarray(im, dtype=np.uint8)


def calc_psnr(orig, comp):
    """RGB 三通道整体 MSE 计算 PSNR（dB），data_range=255。"""
    diff = orig.astype(np.float64) - comp.astype(np.float64)
    mse = np.mean(diff ** 2)
    if mse == 0:
        return float("inf")
    return 10.0 * np.log10(255.0 ** 2 / mse)


def calc_ssim(orig, comp):
    """RGB 三通道分别计算 SSIM 后取平均。"""
    return structural_similarity(
        orig, comp, channel_axis=2, data_range=255
    )


def extract_quality(filename):
    """从文件名中提取 quality 数字用于排序，如 butterfly_50.jpeg -> 50。"""
    m = re.search(r"_(\d+)\.jpe?g$", filename, re.IGNORECASE)
    return int(m.group(1)) if m else 0


def scan_dir(folder):
    """扫描目录：无损图（BMP/PNG）作为原图，JPEG 作为待测文件。"""
    refs, jpegs = [], []
    for name in os.listdir(folder):
        path = os.path.join(folder, name)
        if not os.path.isfile(path):
            continue
        lower = name.lower()
        if lower.endswith((".bmp", ".png")):
            refs.append(path)
        elif re.search(r"\.jpe?g$", lower):
            jpegs.append(path)
    jpegs.sort(key=lambda f: extract_quality(os.path.basename(f)))
    return refs, jpegs


def main():
    parser = argparse.ArgumentParser(
        description="批量计算 JPEG 测试结果的 PSNR / SSIM"
    )
    parser.add_argument("folder",
                        help="图片目录，内含一张 BMP/PNG 原图和若干 JPEG")
    args = parser.parse_args()

    if not os.path.isdir(args.folder):
        sys.exit(f"目录不存在: {args.folder}")

    refs, files = scan_dir(args.folder)
    if not refs:
        sys.exit("目录中未找到 BMP/PNG 原图")
    if len(refs) > 1:
        print(f"[提示] 找到多张无损图，使用第一张作为原图: "
              f"{os.path.basename(refs[0])}")
    if not files:
        sys.exit("目录中未找到任何待测 JPEG 文件")

    ref_path = refs[0]
    ref = load_rgb(ref_path)
    ref_size = os.path.getsize(ref_path)
    print(f"原图: {os.path.basename(ref_path)}  尺寸: {ref.shape[1]}x{ref.shape[0]}  "
          f"大小: {ref_size / 1024:.0f}KB\n")

    rows = []
    for path in files:
        name = os.path.basename(path)
        try:
            comp = load_rgb(path)
        except Exception as e:
            print(f"[错误] 无法解码 {name}: {e}", file=sys.stderr)
            continue
        if comp.shape != ref.shape:
            print(f"[错误] {name} 尺寸 {comp.shape[1]}x{comp.shape[0]} "
                  f"与原图不一致，已跳过", file=sys.stderr)
            continue

        size = os.path.getsize(path)
        rows.append({
            "name": name,
            "size_kb": size / 1024.0,
            "ratio": ref_size / size,
            "psnr": calc_psnr(ref, comp),
            "ssim": calc_ssim(ref, comp),
        })

    # 控制台表格（按显示宽度对齐，兼容中文表头）
    W1, W2, W3, W4, W5 = 28, 10, 10, 12, 10
    print(pad_right("文件", W1) + pad_left("大小(KB)", W2)
          + pad_left("压缩率", W3) + pad_left("PSNR(dB)", W4)
          + pad_left("SSIM", W5))
    print("-" * (W1 + W2 + W3 + W4 + W5))
    print(pad_right(os.path.basename(ref_path), W1)
          + pad_left(f"{ref_size / 1024:.0f}", W2)
          + pad_left("1.00", W3) + pad_left("inf", W4)
          + pad_left("1.0000", W5))
    for r in rows:
        print(pad_right(r["name"], W1)
              + pad_left(f"{r['size_kb']:.0f}", W2)
              + pad_left(f"{r['ratio']:.2f}", W3)
              + pad_left(f"{r['psnr']:.2f}", W4)
              + pad_left(f"{r['ssim']:.4f}", W5))


if __name__ == "__main__":
    main()