# RouteAB 180MHz 结构优化报告 20260430

## 修改范围

| 文件 | 说明 |
| --- | --- |
| `MiniRV.srcs/sources_1/imports/new/myCPU_core.sv` | 增加 EX 阶段 DRAM early request；减少普通 ALU/load/store 的 MEM2/WB 保守 stall；增加 WB 捕获旁路和 MEM2 到下一拍 WB 的 EX 前递选择。 |
| `MiniRV.srcs/sources_1/imports/new/myCPU.sv` | 透传 `perip_req_*` 请求信号。 |
| `MiniRV.srcs/sources_1/new/student_top.sv` | 连接 CPU early request 到外设桥。 |
| `MiniRV.srcs/sources_1/new/perip_bridge.sv` | DRAM 访问使用 early request；DRAM 区间判断改为高位 tag 判断，降低地址比较扇出。 |
| `MiniRV.srcs/sources_1/new/dram_driver.sv` | 在 BRAM 附近加入本地请求寄存器，BRAM 地址端由局部寄存器驱动。 |
| `codex_generate_bits_src012.tcl` | 修正三套测试连续生成时的参数传递。 |
| `codex_write_bit_180_src0.tcl` | 单独生成 src0 前重置 synth/impl run。 |
| `MiniRV.srcs/sim_1/new/tb_miniRV_mem.sv` | 增加可选长仿真和 MMIO 写监视，便于复现 src0 上板阶段。 |

## Timing 对比

| 用例 | 原 180MHz WNS | 优化后 WNS | 优化后 TNS |
| --- | ---: | ---: | ---: |
| src0 | 0.431ns | 0.287ns | 0.000ns |
| src1 | 0.332ns | 0.261ns | 0.000ns |
| src2 | 0.154ns | 0.413ns | 0.000ns |

src2 原关键路径：

```text
ex_mem_alu_result_reg[9]_rep/C -> dram_driver_inst/ram_reg_1_0_5/ADDRBWRADDR[7]
Data Path Delay = 4.597ns
route = 4.338ns，占 94.365%
```

src2 优化后最差路径：

```text
id_ex_rs1_data_reg[17]/C -> dram_driver_inst/req_wen_q_reg_rep/D
Data Path Delay = 4.943ns
route = 3.837ns，占 77.626%
```

原来的 `ex_mem_alu_result -> BRAM ADDR` 长布线路径已不再是报告中的最差路径。

## CPI 和上板风险

这版没有继续靠扩大 stall 过时序。相反，普通数据相关不再对 MEM2/WB 一刀切停顿，ALU 到 ALU、ALU 到 store/load 地址路径可通过前递继续推进。load-use 仍保持保守，只在 load 结果尚未进入可用前递窗口时停顿。

控制相关仍以 EX 级解析为主，避免重新拉长 ID/IF 控制路径。该选择牺牲部分预测收益，但比继续提高控制前递复杂度更适合当前 180MHz 的布线压力。

src0 上板反馈为 37 条基础指令过测，后续性能阶段当前版本可用。该现象提示后续若继续优化，应优先观察性能测试中的计数器/MMIO 和 load/store 密集段，而不是单纯追高 WNS。

## 生成产物

当前保留：

```text
generated_bits/miniRV_SoC_180MHz_routeAB_src0_20260430_1034.bit
generated_bits/miniRV_SoC_180MHz_routeAB_src1_20260430_1034.bit
generated_bits/miniRV_SoC_180MHz_routeAB_src2_20260430_1034.bit
```

每个 bit 同目录保留对应 `.timing.rpt` 和 `.util.rpt`。
