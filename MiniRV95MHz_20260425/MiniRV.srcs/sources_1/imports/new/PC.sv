`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// PC 寄存器
//
// 通过 RESET_VAL 参数同时兼容两种场景：
// 1. 本地功能仿真：PC 从 0x0000_0000 起跑
// 2. 数字孪生 / 上板：PC 从 0x8000_0000 起跑
//////////////////////////////////////////////////////////////////////////////////

module PC #(
    parameter DATAWIDTH = 32,
    parameter RESET_VAL = 32'h0000_0000
)(
    input  logic                   clk,
    input  logic                   rst,
    input  logic [DATAWIDTH - 1:0] npc,
    output logic [DATAWIDTH - 1:0] pc_out
);
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            pc_out <= RESET_VAL;
        end
        else begin
            pc_out <= npc;
        end
    end
endmodule
