`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/04/30 8:26:09
// Design Name: 
// Module Name: Control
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

module Control(
    input  logic [6:0]  opcode      ,
    output logic [1:0]  NpcOp       ,
    output logic        RegWrite    ,
    output logic [1:0]  MemToReg    ,
    output logic        MemWrite    ,
    output logic        OffsetOrigin,
    output logic        ALUSrc      ,
    output logic        ALUAFromPC
);
    // 主控制器：
    // 根据 opcode 产生数据通路控制信号，
    // 包括下一条 PC 来源、是否写寄存器、是否写存储器、写回来源等。
    always_comb begin
        // 先给默认值，避免组合逻辑漏赋值。
        NpcOp        = 2'b00;
        RegWrite     = 1'b0;
        MemToReg     = 2'b00;
        MemWrite     = 1'b0;
        OffsetOrigin = 1'b0;
        ALUSrc       = 1'b0;
        ALUAFromPC   = 1'b0;

        case (opcode)
            // R 型：结果来自 ALU，写回寄存器。
            7'b0110011: begin
                RegWrite = 1'b1;
            end
            // I 型算术：第二个 ALU 操作数来自立即数。
            7'b0010011: begin
                RegWrite = 1'b1;
                ALUSrc   = 1'b1;
            end
            // Load：ALU 先算地址，再把存储器读出的数据写回寄存器。
            7'b0000011: begin
                RegWrite = 1'b1;
                MemToReg = 2'b01;
                ALUSrc   = 1'b1;
            end
            // Store：ALU 先算地址，然后向存储器写数据。
            7'b0100011: begin
                MemWrite = 1'b1;
                ALUSrc   = 1'b1;
            end
            // Branch：是否跳转由 ALU 的 isTrue 决定。
            7'b1100011: begin
                NpcOp = 2'b01;
            end
            // lui：直接把高位立即数写回寄存器。
            7'b0110111: begin
                RegWrite = 1'b1;
                MemToReg = 2'b11;
                ALUSrc   = 1'b1;
            end
            // auipc：A 端改为当前 PC，B 端取立即数。
            7'b0010111: begin
                RegWrite   = 1'b1;
                ALUSrc     = 1'b1;
                ALUAFromPC = 1'b1;
            end
            // jal：下一条 PC = pc + imm，同时把 pc + 4 写回 rd。
            7'b1101111: begin
                NpcOp    = 2'b10;
                RegWrite = 1'b1;
                MemToReg = 2'b10;
            end
            // jalr：下一条 PC = rs1 + imm，再清零最低位，同时把 pc + 4 写回 rd。
            7'b1100111: begin
                NpcOp        = 2'b11;
                RegWrite     = 1'b1;
                MemToReg     = 2'b10;
                OffsetOrigin = 1'b1;
                ALUSrc       = 1'b1;
            end
            default: begin
            end
        endcase
    end
endmodule
