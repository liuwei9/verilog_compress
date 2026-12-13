# verilog_compress

用 Verilog 硬件实现经典压缩算法的开源项目，面向 FPGA/ASIC 场景。

## 项目概览

| 算法 | 类型 | 目录 | 状态 |
| ---- | ---- | ---- | ---- |
| JPEG（灰度） | 有损压缩 | [jpeg/verilog/gray](jpeg/verilog/gray) | 已完成，仿真验证通过 |
| JPEG（RGB/YUV444） | 有损压缩 | [jpeg/verilog/rgb](jpeg/verilog/rgb) | 已完成，仿真验证通过 |
| JPEG（RGB/YUV422） | 有损压缩 | [jpeg/verilog/rgb](jpeg/verilog/rgb) | 已完成，仿真验证通过 |
| gzip | 无损压缩 | [gzip](gzip) | 开发中 |
| JPEG LS | 无损压缩 | - | 计划中 |
| JPEG 2000 | 有损/无损压缩 | - | 计划中 |

## 设计特点

- **全流水架构**：各算法均采用流水线设计，支持连续数据流输入，无帧间断流
- **标准化接口**：输入输出采用 valid/ready/last 握手（AXI-Stream 风格），便于集成到现有系统
- **参数化设计**：图像分辨率、压缩质量等参数支持运行时配置，无需重新综合
- **定点化实现**：浮点运算全部转换为定点（如 DCT 变换采用 Q12 定点系数），避免浮点 IP 核，保证跨平台可移植性

## 目录结构

```
verilog_compress/
├── jpeg/                        # JPEG 编码器
│   ├── document/                # ITU-T.81 标准文档、设计文档
│   ├── img/                     # 压缩性能曲线图（README 引用）
│   └── verilog/
│       ├── gray/                # 灰度图 JPEG 编码器（完整链路）
│       │   ├── src/
│       │   ├── sim/
│       │   └── test_img/        # 仿真激励 BMP 与编码输出样例
│       └── rgb/                 # 彩色图 JPEG 编码器（YUV444）
│           ├── src/
│           ├── sim/
│           └── test_img/        # 仿真激励 BMP 与编码输出样例
└── gzip/                        # gzip 压缩（DEFLATE）
    ├── document/                # LZ77 算法原理笔记、RFC1951/1952
    └── verilog/src/
```

各算法的设计细节请见对应目录下的 README：

- [JPEG 编码器设计说明](jpeg/README.md)
- [gzip 压缩器设计说明](gzip/document/gzip.md)

## 参考资料

- [RFC 1951 - DEFLATE Compressed Data Format](https://www.rfc-editor.org/rfc/rfc1951)
- [RFC 1952 - GZIP File Format](https://www.rfc-editor.org/rfc/rfc1952)
- ITU-T T.81 - JPEG 标准（仓库内 `jpeg/document/itu-t81.pdf`）

## License

本项目采用 [MIT License](LICENSE)。
