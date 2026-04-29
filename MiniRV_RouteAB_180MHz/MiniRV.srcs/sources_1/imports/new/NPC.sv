`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/04/23 12:42:16
// Design Name: 
// Module Name: NPC
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module NPC#(
    parameter   DATAWIDTH = 32
)(
    input  logic                   isTrue   ,
    input  logic [1:0]             npc_op   ,
    input  logic [DATAWIDTH - 1:0] pc       ,
    input  logic [DATAWIDTH - 1:0] offset   ,
    output logic [DATAWIDTH - 1:0] npc      ,
    output logic [DATAWIDTH - 1:0] pcadd4  
);
    // Next PC 生成模块：
    // 根据控制信号选择顺序执行、条件分支、jal 或 jalr 的目标地址。
    logic [DATAWIDTH - 1:0] next_pc;

    assign pcadd4 = pc + 32'd4;

    always_comb begin
        case (npc_op)
            2'b00: next_pc = pcadd4;                           // 顺序执行
            2'b01: next_pc = isTrue ? (pc + offset) : pcadd4; // 条件分支
            2'b10: next_pc = pc + offset;                      // jal
            2'b11: next_pc = {offset[DATAWIDTH - 1:1], 1'b0}; // jalr，最低位清零
            default: next_pc = pcadd4;
        endcase
    end

    assign npc = next_pc;

endmodule
