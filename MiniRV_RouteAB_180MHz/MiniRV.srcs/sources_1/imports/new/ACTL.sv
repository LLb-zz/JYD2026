`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/05/03 11:25:24
// Design Name: 
// Module Name: ACTL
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

module ACTL(
    input  logic [6:0] opcode       ,
    input  logic [3:0] funct        ,
    output logic [3:0] ALUControl    
);
    // ALU 控制译码模块：
    // 根据 opcode 和 funct 生成 ALUControl，供 ALU 执行具体运算或比较。
    localparam [3:0] ALU_ADD = 4'h0;
    localparam [3:0] ALU_SUB = 4'h1;
    localparam [3:0] ALU_AND = 4'h2;
    localparam [3:0] ALU_OR  = 4'h3;
    localparam [3:0] ALU_XOR = 4'h4;
    localparam [3:0] ALU_SLL = 4'h5;
    localparam [3:0] ALU_SRL = 4'h6;
    localparam [3:0] ALU_SRA = 4'h7;
    localparam [3:0] ALU_BEQ = 4'h8;
    localparam [3:0] ALU_BNE = 4'h9;
    localparam [3:0] ALU_BLT = 4'hA;
    localparam [3:0] ALU_BGE = 4'hB;
    localparam [3:0] ALU_SLT = 4'hC;
    localparam [3:0] ALU_SLTU = 4'hD;
    localparam [3:0] ALU_BLTU = 4'hE;
    localparam [3:0] ALU_BGEU = 4'hF;

    always_comb begin
        ALUControl = ALU_ADD;

        case (opcode)
            // R 型指令直接用 funct[3:0] 区分不同算术逻辑操作。
            7'b0110011: begin
                case (funct)
                    4'b0000: ALUControl = ALU_ADD;
                    4'b1000: ALUControl = ALU_SUB;
                    4'b0001: ALUControl = ALU_SLL;
                    4'b0010: ALUControl = ALU_SLT;
                    4'b0011: ALUControl = ALU_SLTU;
                    4'b0100: ALUControl = ALU_XOR;
                    4'b0101: ALUControl = ALU_SRL;
                    4'b1101: ALUControl = ALU_SRA;
                    4'b0111: ALUControl = ALU_AND;
                    4'b0110: ALUControl = ALU_OR;
                    default: ALUControl = ALU_ADD;
                endcase
            end
            // I 型算术指令只看 funct3；
            // 其中移位右指令需要用 funct[3] 区分逻辑右移和算术右移。
            7'b0010011: begin
                case (funct[2:0])
                    3'b000: ALUControl = ALU_ADD;
                    3'b010: ALUControl = ALU_SLT;
                    3'b011: ALUControl = ALU_SLTU;
                    3'b100: ALUControl = ALU_XOR;
                    3'b001: ALUControl = ALU_SLL;
                    3'b101: ALUControl = funct[3] ? ALU_SRA : ALU_SRL;
                    3'b111: ALUControl = ALU_AND;
                    3'b110: ALUControl = ALU_OR;
                    default: ALUControl = ALU_ADD;
                endcase
            end
            // Load / Store / auipc / jalr 的 ALU 功能都是地址加法。
            7'b0000011,
            7'b0100011,
            7'b0010111,
            7'b1100111: begin
                ALUControl = ALU_ADD;
            end
            // 分支指令输出比较型控制码，由 ALU 产生 isTrue。
            7'b1100011: begin
                case (funct)
                    4'b0000: ALUControl = ALU_BEQ;
                    4'b0001: ALUControl = ALU_BNE;
                    4'b0100: ALUControl = ALU_BLT;
                    4'b0101: ALUControl = ALU_BGE;
                    4'b0110: ALUControl = ALU_BLTU;
                    4'b0111: ALUControl = ALU_BGEU;
                    default: ALUControl = ALU_BEQ;
                endcase
            end
            default: begin
                ALUControl = ALU_ADD;
            end
        endcase
    end
endmodule
