# MiniRV RouteAB 180MHz

MiniRV 六级流水线 Route A+B 优化版，已切换为 180MHz CPU 时钟。目录结构参考数字孪生平台模板工程：

```text
MiniRV_RouteAB_180MHz_GitHub/
├─ coe/                         # src0/src1/src2 初始化文件
├─ MiniRV_RouteAB_180MHz/        # Vivado 工程
│  ├─ MiniRV.xpr
│  ├─ MiniRV.srcs/
│  ├─ generated_bits/            # 已生成的 180MHz bit/timing/util
│  ├─ codex_generate_bits_src012.tcl
│  ├─ codex_prepare_testcase.tcl
│  └─ RouteAB_180MHz试跑报告_20260429.md
├─ FunctionPin-V2.1.pdf
└─ xc7k325t-V2.1.pdf
```

## 当前结果

| 用例 | 频率 | WNS |
| --- | ---: | ---: |
| src0 | 180MHz | 0.431ns |
| src1 | 180MHz | 0.332ns |
| src2 | 180MHz | 0.154ns |

最终 bitstream 位于：

```text
MiniRV_RouteAB_180MHz/generated_bits/
```

## 重新生成三套 bit

在 PowerShell 中执行：

```powershell
cd D:\FPGA\MiniRV_RouteAB_180MHz_GitHub\MiniRV_RouteAB_180MHz
& 'D:\Xilinx\2025.2\Vivado\bin\vivado.bat' -mode batch -source .\codex_generate_bits_src012.tcl
```

脚本会依次切换 `coe/src0`、`coe/src1`、`coe/src2`，转换为 `irom_init.mem` / `dram_init.mem`，然后生成对应 bit 和 timing/util 报告。
