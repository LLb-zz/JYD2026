`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/04/18 11:22:17
// Design Name: 
// Module Name: IMMGEN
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

module IMMGEN#(
    parameter   DATAWIDTH = 32	
)(
    input  logic [31:0]            instr   ,
    output logic [DATAWIDTH - 1:0] imm       
);
    // 立即数生成器：
    // 根据不同指令格式，从 instr 中拼出带符号扩展的立即数。
    logic [6:0] opcode;

    assign opcode = instr[6:0];

    always_comb begin
        case (opcode)
            // I 型：load、addi 类、jalr
            7'b0000011,
            7'b0010011,
            7'b1100111:
                imm = {{20{instr[31]}}, instr[31:20]};

            // S 型：store
            7'b0100011:
                imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};

            // B 型：branch，最低位补 0
            7'b1100011:
                imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};

            // U 型：lui / auipc，高 20 位左移 12 位
            7'b0110111,
            7'b0010111:
                imm = {instr[31:12], 12'b0};

            // J 型：jal，最低位补 0
            7'b1101111:
                imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

            default:
                imm = '0;
        endcase
    end
endmodule
