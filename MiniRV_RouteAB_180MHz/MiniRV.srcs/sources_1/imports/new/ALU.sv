`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/05/01 10:31:41
// Design Name: 
// Module Name: ALU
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

module ALU#(
    parameter   DATAWIDTH = 32	
)(
    input  logic [DATAWIDTH - 1:0]  A           ,
    input  logic [DATAWIDTH - 1:0]  B           ,
    input  logic [3:0]              ALUControl  ,
    output logic [DATAWIDTH - 1:0]  Result      ,
    output logic                    isTrue        
);
    // ALU 既负责普通算术逻辑运算，也负责分支比较。
    // Result 用于写回或地址计算，isTrue 主要给分支指令决定是否跳转。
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

    // 有符号比较和算术右移时使用的有符号视图。
    logic signed [DATAWIDTH - 1:0] signed_a;
    logic signed [DATAWIDTH - 1:0] signed_b;

    assign signed_a = A;
    assign signed_b = B;

    always_comb begin
        Result = '0;
        isTrue = 1'b0;

        case (ALUControl)
            // 基本算术逻辑运算
            ALU_ADD: begin
                Result = A + B;
            end
            ALU_SUB: begin
                Result = A - B;
            end
            ALU_AND: begin
                Result = A & B;
            end
            ALU_OR: begin
                Result = A | B;
            end
            ALU_XOR: begin
                Result = A ^ B;
            end
            ALU_SLL: begin
                Result = A << B[4:0];
            end
            ALU_SRL: begin
                Result = A >> B[4:0];
            end
            ALU_SRA: begin
                Result = signed_a >>> B[4:0];
            end
            // slt / sltu 既返回 0/1，也把比较结果送到 isTrue。
            ALU_SLT: begin
                Result = {{(DATAWIDTH - 1){1'b0}}, (signed_a < signed_b)};
                isTrue = (signed_a < signed_b);
            end
            ALU_SLTU: begin
                Result = {{(DATAWIDTH - 1){1'b0}}, (A < B)};
                isTrue = (A < B);
            end
            // 分支比较类运算：
            // 真正决定是否跳转的是 isTrue。
            ALU_BEQ: begin
                Result = A - B;
                isTrue = (A == B);
            end
            ALU_BNE: begin
                Result = A - B;
                isTrue = (A != B);
            end
            ALU_BLT: begin
                Result = {{(DATAWIDTH - 1){1'b0}}, (signed_a < signed_b)};
                isTrue = (signed_a < signed_b);
            end
            ALU_BGE: begin
                Result = {{(DATAWIDTH - 1){1'b0}}, (signed_a >= signed_b)};
                isTrue = (signed_a >= signed_b);
            end
            ALU_BLTU: begin
                Result = {{(DATAWIDTH - 1){1'b0}}, (A < B)};
                isTrue = (A < B);
            end
            ALU_BGEU: begin
                Result = {{(DATAWIDTH - 1){1'b0}}, (A >= B)};
                isTrue = (A >= B);
            end
            default: begin
                Result = '0;
                isTrue = 1'b0;
            end
        endcase
    end
endmodule
