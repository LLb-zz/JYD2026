`timescale 1ns / 1ps

module display_seg(
    input  logic        clk,
    input  logic        rst,
    input  logic [31:0] s,
    output logic [6:0]  seg1,
    output logic [6:0]  seg2,
    output logic [6:0]  seg3,
    output logic [6:0]  seg4,
    output logic [7:0]  ans
);
    logic [4:0] count;
    logic [3:0] digit1;
    logic [3:0] digit2;
    logic [3:0] digit3;
    logic [3:0] digit4;

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            count <= 5'd0;
        end
        else begin
            count <= count + 5'd1;
        end
    end

    always_comb begin
        case (count[4])
            1'b0: begin
                ans = 8'b1010_1010;
                digit1 = s[7:4];
                digit2 = s[15:12];
                digit3 = s[23:20];
                digit4 = s[31:28];
            end
            default: begin
                ans = 8'b0101_0101;
                digit1 = s[3:0];
                digit2 = s[11:8];
                digit3 = s[19:16];
                digit4 = s[27:24];
            end
        endcase
    end

    seg7 seg1_inst(.din(digit1), .dout(seg1));
    seg7 seg2_inst(.din(digit2), .dout(seg2));
    seg7 seg3_inst(.din(digit3), .dout(seg3));
    seg7 seg4_inst(.din(digit4), .dout(seg4));

endmodule
