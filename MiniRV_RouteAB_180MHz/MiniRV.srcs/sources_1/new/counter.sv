`timescale 1ns / 1ps

module counter(
    input  logic         clk,
    input  logic         rst,
    input  logic         start_i,
    output logic [31:0]  cnt_gray
);
    logic [15:0] cnt_1ms;
    logic [31:0] cnt_ms;

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt_1ms <= 16'd0;
        end
        else if (start_i) begin
            if (cnt_1ms == 16'd49_999) begin
                cnt_1ms <= 16'd0;
            end
            else begin
                cnt_1ms <= cnt_1ms + 16'd1;
            end
        end
        else begin
            cnt_1ms <= 16'd0;
        end
    end

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt_ms <= 32'd0;
        end
        else if (start_i && (cnt_1ms == 16'd49_999)) begin
            cnt_ms <= cnt_ms + 32'd1;
        end
    end

    assign cnt_gray = cnt_ms ^ (cnt_ms >> 1);

endmodule
