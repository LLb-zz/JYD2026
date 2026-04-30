`timescale 1ns / 1ps

module myCPU #(
    parameter DATAWIDTH = 32,
    parameter RESET_VAL = 32'h0000_0000,
    parameter bit FAST_TIMING_MODE = 1'b1,
    parameter bit ENABLE_PERF_COUNTERS = 1'b0,
    parameter bit ENABLE_JALR_TARGET_CACHE = 1'b0
)(
    input  logic         cpu_rst,
    input  logic         cpu_clk,

    output logic [31:0]  irom_addr,
    input  logic [31:0]  irom_data,

    output logic [31:0]  perip_addr,
    output logic         perip_wen,
    output logic [ 1:0]  perip_mask,
    output logic [31:0]  perip_wdata,
    output logic [31:0]  perip_req_addr,
    output logic         perip_req_wen,
    output logic [ 1:0]  perip_req_mask,
    output logic [31:0]  perip_req_wdata,
    input  logic [31:0]  perip_rdata
);
    logic [31:0] perf_cycle_unused;
    logic [31:0] perf_instret_unused;
    logic [31:0] perf_stall_unused;
    logic [31:0] perf_load_stall_unused;
    logic [31:0] perf_ctrl_stall_unused;
    logic [31:0] perf_branch_unused;
    logic [31:0] perf_branch_taken_unused;
    logic [31:0] perf_jal_unused;
    logic [31:0] perf_jalr_unused;
    logic [31:0] perf_pred_taken_unused;
    logic [31:0] perf_pred_miss_unused;

    logic        debug_wb_have_inst_unused;
    logic [31:0] debug_wb_pc_unused;
    logic        debug_wb_ena_unused;
    logic [ 4:0] debug_wb_reg_unused;
    logic [31:0] debug_wb_value_unused;

    myCPU_core #(
        .DATAWIDTH(DATAWIDTH),
        .RESET_VAL(RESET_VAL),
        .FAST_TIMING_MODE(FAST_TIMING_MODE),
        .ENABLE_PERF_COUNTERS(ENABLE_PERF_COUNTERS),
        .ENABLE_JALR_TARGET_CACHE(ENABLE_JALR_TARGET_CACHE)
    ) core_inst (
        .cpu_rst(cpu_rst),
        .cpu_clk(cpu_clk),
        .irom_addr(irom_addr),
        .irom_rdata(irom_data),
        .perip_addr(perip_addr),
        .perip_wen(perip_wen),
        .perip_mask(perip_mask),
        .perip_wdata(perip_wdata),
        .perip_req_addr(perip_req_addr),
        .perip_req_wen(perip_req_wen),
        .perip_req_mask(perip_req_mask),
        .perip_req_wdata(perip_req_wdata),
        .perip_rdata(perip_rdata),
        .perf_cycle(perf_cycle_unused),
        .perf_instret(perf_instret_unused),
        .perf_stall(perf_stall_unused),
        .perf_load_stall(perf_load_stall_unused),
        .perf_ctrl_stall(perf_ctrl_stall_unused),
        .perf_branch(perf_branch_unused),
        .perf_branch_taken(perf_branch_taken_unused),
        .perf_jal(perf_jal_unused),
        .perf_jalr(perf_jalr_unused),
        .perf_pred_taken(perf_pred_taken_unused),
        .perf_pred_miss(perf_pred_miss_unused),
        .debug_wb_have_inst(debug_wb_have_inst_unused),
        .debug_wb_pc(debug_wb_pc_unused),
        .debug_wb_ena(debug_wb_ena_unused),
        .debug_wb_reg(debug_wb_reg_unused),
        .debug_wb_value(debug_wb_value_unused)
    );
endmodule
