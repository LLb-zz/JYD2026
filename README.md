# MiniRV Stable Board Release

本仓库主分支改为实际上板效果更好的 `MiniRV95MHz_20260425` 稳定版。之前的 Route A+B 180MHz 提频版已经保留在远端分支 `routeab-180mhz`，可作为后续时序优化参考。

```text
MiniRV_RouteAB_180MHz_GitHub/
├─ coe/                         # src0/src1/src2 测试初始化文件
├─ MiniRV95MHz_20260425/         # 当前推荐上板 Vivado 工程
│  ├─ MiniRV.xpr
│  ├─ MiniRV.srcs/
│  ├─ generated_bits/            # 已验证 bit/timing
│  └─ *.tcl                      # 常用综合、实现、仿真脚本
├─ 工程使用说明与测试切换流程.md
├─ 整理说明.md
├─ FunctionPin-V2.1.pdf
└─ xc7k325t-V2.1.pdf
```

## 当前推荐

直接打开：

```text
MiniRV95MHz_20260425/MiniRV.xpr
```

推荐优先使用 `MiniRV95MHz_20260425/generated_bits/` 下的三套测试 bit：

| 用例 | bit 文件 | WNS |
| --- | --- | ---: |
| src0 | `miniRV_SoC_freq95_noperf_nojalrcache_src0_20260425_1258.bit` | 0.708ns |
| src1 | `miniRV_SoC_freq95_noperf_nojalrcache_src1_20260425_1321.bit` | 0.606ns |
| src2 | `miniRV_SoC_freq95_noperf_nojalrcache_src2_20260425_1344.bit` | 0.273ns |

## 分支说明

- `main`：稳定上板版，来自 `D:\FPGA\MiniRV--20260425\MiniRV工程整理_20260425`。
- `routeab-180mhz`：Route A+B 180MHz 试验版，三套测试 timing 通过，但板上效果弱于稳定版。

如需重新生成 bit，可参考 `工程使用说明与测试切换流程.md`，先切换 `coe/src0`、`coe/src1` 或 `coe/src2`，再运行 Vivado 实现脚本。
