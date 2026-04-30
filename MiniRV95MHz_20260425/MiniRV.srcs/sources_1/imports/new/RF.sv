`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2024/05/08 12:42:16
// Design Name: 
// Module Name: RF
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

module RF #(
    parameter   ADDR_WIDTH = 5  ,
    parameter   DATAWIDTH  = 32
)(
    input  logic                    clk            ,
    input  logic                    rst            ,
    // Write rd                   
    input  logic                    wen      ,
    input  logic [ADDR_WIDTH - 1:0] waddr    ,
    input  logic [DATAWIDTH - 1:0]  wdata       ,
    // Read  rs1 rs2
    input  logic [ADDR_WIDTH - 1:0] rR1   ,
    input  logic [ADDR_WIDTH - 1:0] rR2   ,

    output logic [DATAWIDTH - 1:0]  rR1_data  ,
    output logic [DATAWIDTH - 1:0]  rR2_data
);
    // 32 个通用寄存器组成的寄存器堆。
    // x0 恒为 0，因此写 x0 会被忽略，读 x0 直接返回 0。
    logic [DATAWIDTH - 1:0] reg_bank [31:0];
    integer i;

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            for (i = 0; i < 32; i = i + 1) begin
                reg_bank[i] <= '0;
            end
        end
        else if (wen && (waddr != '0)) begin
            reg_bank[waddr] <= wdata;
        end
    end

    // 组合读端口
    always_comb begin
        if (rR1 == '0) begin
            rR1_data = '0;
        end
        else begin
            rR1_data = reg_bank[rR1];
        end

        if (rR2 == '0) begin
            rR2_data = '0;
        end
        else begin
            rR2_data = reg_bank[rR2];
        end
    end

endmodule
