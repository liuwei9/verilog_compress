# JPEG 编码器

基于 Verilog 的 JPEG 基线（Baseline）编码器，遵循 ITU-T T.81 标准。

包含两个版本：

| 版本 | 目录 | 输入格式 | 状态 |
| --- | --- | --- | --- |
| 灰度版 | [verilog/gray](verilog/gray) | 8bit 灰度像素 | 完整链路，仿真验证通过 |
| 彩色版 | [verilog/rgb](verilog/rgb) | 32bit RGB（{0, R, G, B}） | 完整链路，仿真验证通过 |

## 特性

- 图像分辨率运行时配置（`cfg_img_h` / `cfg_img_w`）；支持的最大分辨率由 `MAX_IMG_H` / `MAX_IMG_W` 参数决定（决定行缓冲等资源规模，默认 1920×1080，可按需调整）
- 压缩质量可调：`cfg_quality` 输入 1~100，运行时切换量化表
- 彩色版内置 RGB→YUV444 色彩空间转换（定点化 BT.601）
- 64bit 数据位宽的流式输入输出
- 全流水线设计，8×8 块连续处理

## 整体架构

```javascript
                    ┌─────────────┐
 像素流 ──────────► │  输入缓冲    │  行缓冲拼接，组织 8×8 块
 (64bit, AXIS风格)  │  in_buf_top │  彩色版内含 RGB→YUV 转换
                    └──────┬──────┘
                           ▼
                    ┌─────────────┐
                    │  2D-DCT     │  行列分解，Q12 定点余弦系数
                    │  jpeg_dct   │
                    └──────┬──────┘
                           ▼
                    ┌─────────────┐
                    │  量化        │  乘法代替除法（预计算倒数表），
                    │  jpeg_quant │  ZigZag 扫描 + 零游程统计
                    └──────┬──────┘
                           ▼
                    ┌─────────────┐
                    │  哈夫曼编码  │  DC 差分编码 + AC 游程编码，
                    │ jpeg_huffman│  查表（标准亮度/色度哈夫曼表）
                    └──────┬──────┘
                           ▼
                    ┌─────────────┐
 码流 ◄──────────── │  码流拼接    │  文件头（SOI/DQT/SOF0/DHT/SOS）
 (64bit)            │  jpeg_ctrl  │  + 变长码拼接成 64bit 对齐输出
                    └─────────────┘
```

## 模块说明（灰度版）

| 模块 | 功能 |
| --- | --- |
| `jpeg_top` | 顶层，例化并连接各子模块 |
| `jpeg_head` | 生成 JPEG 文件头（SOI、DQT、SOF0、DHT、SOS 各段） |
| `jpeg_in_buf_top` / `jpeg_in_buf` / `jpeg_in_buf_ctrl` | 输入缓冲：行缓存与 8×8 块组织 |
| `jpeg_dct` | 8×8 二维离散余弦变换 |
| `jpeg_quant_table` | 量化表管理，根据 `cfg_quality` 生成实际量化值 |
| `jpeg_quant` | 量化 + ZigZag 扫描 + 零游程计数 |
| `jpeg_huffman` | 哈夫曼编码控制：DC 差分、AC 游程，产生查表地址 |
| `jpeg_dc_table` / `jpeg_ac_table` | 标准 DC/AC 哈夫曼码表（ROM） |
| `jpeg_ctrl` | 文件头与编码码流的拼接，输出 64bit 对齐码流 |
| `common/spram.v` / `stream_fifo.v` / `stream_pipe.v` | 通用存储与流控单元 |

## 模块说明（彩色版）

彩色版与灰度版架构相同，DCT、量化、码流拼接等核心模块复用同一设计，差异如下：

| 模块 | 与灰度版的差异 |
| --- | --- |
| `jpeg_head_yuv444` | 替代 `jpeg_head`；文件头携带 2 张量化表（亮度 + 色度）、3 分量 SOF0 和 4 张哈夫曼表 |
| `jpeg_in_buf_yuv444` | 输入缓冲内完成 RGB→YUV444 转换（定点 BT.601），按 Y / Cb / Cr 轮流输出 8×8 块 |
| `jpeg_lum_dc_table` / `jpeg_lum_ac_table` | 亮度 DC/AC 哈夫曼码表（ROM） |
| `jpeg_chrom_dc_table` / `jpeg_chrom_ac_table` | 色度 DC/AC 哈夫曼码表（ROM） |
| `jpeg_huffman` | Y / Cb / Cr 三个分量各自维护 DC 预测器，按分量选择亮度/色度码表 |
| `jpeg_ctrl` | 按 MCU 计数（Y + Cb + Cr 三块为一个 MCU），帧结束判定以 MCU 为单位 |

采样格式为 YUV444（无 chroma 下采样，每个 MCU 含 Y、Cb、Cr 各一个 8×8 块），输出为标准 JFIF 兼容码流，可直接用图片查看器打开。

## 关键实现

### DCT 定点化

采用行列分解实现 2D-DCT，余弦系数矩阵量化为 Q12 定点（如 0.4904 → 2009），全部使用整数乘加完成，系数表见 `jpeg_dct.v` 头部注释（浮点值与定点值对照）。

### 量化：乘法代替除法

量化为除法运算，FPGA 上代价高。本设计预计算量化表的倒数存入 `common/divLumMatrix.mem`（18bit），硬件中只做一次乘法和舍入：

```javascript
quant_result ≈ dct_coeff × (1/Q)   （Q 为量化表值）
```

`quantLumMatrix.mem` / `quantChromMatrix.mem` 为原始量化表，用于生成 JPEG 文件头中的 DQT 段。

### 色彩空间转换（彩色版）

`jpeg_in_buf_yuv444.v` 中实现定点化 BT.601 转换，三级流水：

```javascript
Y  = 19595R + 38470G + 7471B                  （>>16）
Cb = -11058R - 21710G + 32768B + 8388608      （>>16，含 +128 偏移）
Cr = 32768R - 27439G - 5329B + 8388608        （>>16，含 +128 偏移）
```

其中 Cb/Cr 公式中的 `8388608` 即 `128<<16`，色度直流偏移在转换时一并加入。

## 接口定义（jpeg_top）

| 信号 | 方向 | 说明 |
| --- | --- | --- |
| `cfg_img_h` / `cfg_img_w` | input [15:0] | 图像高度/宽度，运行时配置 |
| `cfg_quality` | input [6:0] | 压缩质量 1~100 |
| `jpeg_start` | input | 启动一帧编码 |
| `s_data` / `s_data_valid` / `s_data_last` / `s_data_ready` | 输入流 | 像素输入（灰度版 64bit + keep，彩色版 32bit RGB） |
| `m_data` / `m_data_keep` / `m_data_valid` / `m_data_last` | 输出流 | 64bit JPEG 码流输出 |

参数：

| 参数 | 默认 | 说明 |
| --- | --- | --- |
| `MAX_IMG_H` / `MAX_IMG_W` | 1080 / 1920 | 可编码的最大图像尺寸，决定行缓冲等内部资源规模；实际编码分辨率由 `cfg_img_h` / `cfg_img_w` 运行时指定，只需不超过该上限 |
| `QUANT_LUM_PATH` / `DIV_LUM_PATH` | .mem 路径 | 量化表/倒数表初始化文件路径 |
| `QUANT_CHROM_PATH` / `DIV_CHROM_PATH` | .mem 路径 | 色度表（仅彩色版） |

## 快速开始（仿真）

仿真无需任何软件参考模型：testbench 直接读取 BMP 位图作为激励，编码结果按字节写回 `.jpeg` 文件，仿真结束后用任意图片查看器打开即可验证正确性。

两个版本各有独立的仿真脚本，流程相同：

- 灰度版：`verilog/gray/sim/tb_top.sv`
- 彩色版：`verilog/rgb/sim/tb_top.sv`

下面以灰度版为例，彩色版操作相同，区别仅在于：激励为 RGB BMP 图，`tb_top.sv` 中需额外替换 `QUANT_CHROM_PATH` / `DIV_CHROM_PATH` 两个色度表路径。

### 1. 替换 testbench 中的绝对路径

打开 `verilog/gray/sim/tb_top.sv`，修改以下三处路径为本地实际路径：

```systemverilog
// (1) 量化表/倒数表 .mem 文件，指向仓库内 jpeg/verilog/gray/src/common/ 目录
parameter QUANT_LUM_PATH = ".../jpeg/verilog/gray/src/common/quantLumMatrix.mem";
parameter DIV_LUM_PATH   = ".../jpeg/verilog/gray/src/common/divLumMatrix.mem";

// (2) 生成的 JPEG 输出路径前缀（仿真会输出 dut_gray_jpeg_5.jpeg、_10.jpeg ... _100.jpeg）
string jpeg_path_pre = ".../img/dut_gray_jpeg";

// (3) 输入激励：BMP 灰度图
load_img(".../img/dut_gray_img.bmp");
```

激励图片要求：

- BMP 格式位图（灰度版用灰度图，彩色版用 RGB 图），testbench 默认激励分辨率为 720×1280
- 使用其他分辨率时，同步修改 `tb_top.sv` 中的 `MAX_IMG_H` / `MAX_IMG_W` 参数和 `cfg_img_h` / `cfg_img_w` 配置

### 2. 运行仿真

将 `verilog/gray/src/` 下全部 `.v` 文件（含 `common/` 子目录）与 `verilog/gray/sim/tb_top.sv` 加入仿真工程，运行 `tb_top` 即可。支持 Vivado xsim、QuestaSim、VCS 等支持 SystemVerilog 的仿真器。

### 3. 查看结果

仿真自动扫描 quality = 5~100（步进 5），共生成 20 张 JPEG 图片到步骤 1 中设置的输出路径，直接打开即可对比不同质量档位下的压缩效果与画质。

## 资源占用

以下已KU5P综合后的资源进行说明

### RGB

#### YUV444
| 最大分辨率 | LUT  |  FF  | BRAM | DSP  |
| :--------: | :--: | :--: | :--: | :--: |
| 1280\*720  | 3132 | 3561 |  38  |  36  |
| 1920\*1080 | 3134 | 3562 |  38  |  36  |
| 2560\*1440 | 3149 | 3570 |  62  |  36  |
| 3840\*2160 | 3141 | 3571 |  62  |  36  |

### GRAY
| 最大分辨率 | LUT  |  FF  | BRAM | DSP  |
| :--------: | :--: | :--: | :--: | :--: |
| 1280\*720  | 2785 | 2364 |  21  |  22  |
| 1920\*1080 | 2801 | 2365 |  21  |  22  |
| 2560\*1440 | 2821 | 2385 |  21  |  22  |
| 3840\*2160 | 2799 | 2386 |  21  |  22  |

## 压缩性能

### RGB

#### YUV444
![](./img/yuv444_psnr.png)

### GRAY

![](./img/gray_psnr.png)



## TODO

- [ ] YUV422 采样支持（当前彩色版为 YUV444）
- [ ] YUV420 采样支持（当前彩色版为 YUV444）