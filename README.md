# verilog_compress

用 Verilog 硬件实现经典压缩算法的开源项目，面向 FPGA/ASIC 场景。

## 项目概览

| 算法 | 类型 | 目录 | 状态 |
| ---- | ---- | ---- | ---- |
| JPEG（灰度） | 有损压缩 | [jpeg/verilog/gray](jpeg/verilog/gray) | 已完成，仿真验证通过 |
| JPEG（RGB，YUV444/YUV422） | 有损压缩 | [jpeg/verilog/rgb](jpeg/verilog/rgb) | 已完成，仿真验证通过 |
| gzip | 无损压缩 | [gzip](gzip) | 开发中，当前主要实现 LZ77 相关逻辑 |
| JPEG LS | 无损压缩 | - | 计划中 |
| JPEG 2000 | 有损/无损压缩 | - | 计划中 |

JPEG 彩色版通过顶层参数 `YUV` 选择采样格式：`"YUV444"`（默认）或 `"YUV422"`，分别对应 4:4:4 和水平色度 2:1 下采样的 4:2:2。YUV420 尚未完成。

## 设计特点

- **流水线架构**：JPEG 编码链路采用流水线设计，支持连续数据流输入和 8×8 块连续处理
- **流式接口**：输入采用 `valid/ready/last` 握手，输出采用 `valid/keep/last` 描述 JPEG 码流，整体为 AXI-Stream 风格；当前输出端没有 `ready` 反压信号
- **灵活配置**：实际图像分辨率和压缩质量支持运行时配置；最大图像分辨率、彩色采样格式等通过 Verilog `parameter` 在综合前配置
- **定点化实现**：JPEG 的 DCT、RGB→YCbCr 转换等均采用定点运算，例如 DCT 使用 Q12 定点余弦系数，避免依赖浮点 IP 核

## 目录结构

```
verilog_compress/
├── jpeg/                        # JPEG 编码器
│   ├── document/                # ITU-T T.81 标准文档、设计文档
│   ├── img/                     # 压缩性能曲线图（README 引用）
│   └── verilog/
│       ├── gray/                # 灰度图 JPEG 编码器（完整链路）
│       │   ├── src/
│       │   ├── sim/
│       │   └── test_img/        # 仿真激励 BMP 与编码输出样例
│       └── rgb/                 # 彩色图 JPEG 编码器（YUV444/YUV422）
│           ├── src/
│           ├── sim/
│           └── test_img/
│               ├── img_yuv444/  # YUV444 仿真激励与编码输出样例
│               └── img_yuv422/  # YUV422 仿真激励与编码输出样例
└── gzip/                        # gzip 压缩（DEFLATE，开发中）
    ├── document/                # LZ77 算法原理笔记、RFC1951/1952
    └── verilog/src/             # LZ77、哈希及输入缓冲相关实现
```

各算法的设计细节、接口说明、仿真方法及压缩性能数据请见对应目录下的文档：

- [JPEG 编码器设计说明](jpeg/README.md)
- [gzip 压缩器设计说明](gzip/document/gzip.md)

## 参考资料

- [RFC 1951 - DEFLATE Compressed Data Format](https://www.rfc-editor.org/rfc/rfc1951)
- [RFC 1952 - GZIP File Format](https://www.rfc-editor.org/rfc/rfc1952)
- ITU-T T.81 - JPEG 标准（仓库内 `jpeg/document/itu-t81.pdf`）

## License

本项目采用 [MIT License](LICENSE)。
