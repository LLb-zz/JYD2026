# MiniRV RouteAB 180MHz

这是 MiniRV 的 180MHz RouteAB 结构优化版。仓库按数字孪生平台模板工程习惯保留必要文件：Vivado 工程、源码/约束/IP 配置、三套测试 COE、生成 bit 与时序报告、板卡资料。

`main` 分支保留 95MHz 上板稳定版；`routeab-180mhz` 分支为当前 180MHz RouteAB 可用版。

## 目录结构

```text
MiniRV_RouteAB_180MHz_GitHub/
├─ coe/
│  ├─ src0/
│  ├─ src1/
│  └─ src2/
├─ MiniRV_RouteAB_180MHz/
│  ├─ MiniRV.xpr
│  ├─ MiniRV.srcs/
│  │  ├─ constrs_1/
│  │  ├─ sim_1/
│  │  └─ sources_1/
│  ├─ generated_bits/
│  ├─ codex_prepare_testcase.tcl
│  ├─ codex_generate_bits_src012.tcl
│  └─ RouteAB_180MHz_struct_opt_report_20260430.md
├─ FunctionPin-V2.1.pdf
└─ xc7k325t-V2.1.pdf
```

## 当前 180MHz 结果

优化后保留三套 180MHz bit：

| 用例 | bit 时间戳 | WNS | TNS |
| --- | --- | ---: | ---: |
| src0 | 20260430_1034 | 0.287ns | 0.000ns |
| src1 | 20260430_1034 | 0.261ns | 0.000ns |
| src2 | 20260430_1034 | 0.413ns | 0.000ns |

bit 与报告位置：

```text
MiniRV_RouteAB_180MHz/generated_bits/
```

## 重新生成三套 bit

在 PowerShell 中执行：

```powershell
cd D:\FPGA\MiniRV_RouteAB_180MHz_GitHub\MiniRV_RouteAB_180MHz
& 'D:\Xilinx\2025.2\Vivado\bin\vivado.bat' -mode batch -source .\codex_generate_bits_src012.tcl
```

脚本会依次切换 `../coe/src0`、`../coe/src1`、`../coe/src2`，生成 `irom_init.mem` / `dram_init.mem`，并输出对应 bit、timing、util 报告。

## 说明

这版主要优化了 DRAM 地址长布线，并减少六级流水中过度保守的普通数据相关 stall。src0 上板现象已按用户反馈确认为可用；95MHz 稳定版仍保留在 `main` 分支作为对照。
