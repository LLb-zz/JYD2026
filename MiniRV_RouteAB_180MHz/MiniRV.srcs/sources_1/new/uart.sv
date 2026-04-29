`timescale 1ns / 1ps

module uart #(
    parameter CLK_FREQ = 50_000_000,
    parameter BAUD_RATE = 115_200
)(
    input wire clk,
    input wire rst_n,
    input wire rx,
    output reg [7:0] rx_data,
    output reg rx_ready,
    output reg tx,
    input wire [7:0] tx_data,
    input wire tx_start,
    output reg tx_busy
);
    localparam BAUD_DIV = CLK_FREQ / BAUD_RATE;

    reg [1:0] rx_state;
    reg [12:0] rx_cnt;
    reg [7:0] rx_shift;
    reg rx_d0;
    reg rx_d1;
    reg rx_d2;
    reg [3:0] rx_bit_cnt;
    reg rx_ready_pulse;
    reg [15:0] rx_ready_cnt;

    reg [3:0] tx_state;
    reg [12:0] tx_cnt;
    reg [3:0] tx_bit_cnt;
    reg [9:0] tx_shift;

    wire rx_negedge = rx_d2 & ~rx_d1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_d0 <= 1'b1;
            rx_d1 <= 1'b1;
            rx_d2 <= 1'b1;
        end
        else begin
            rx_d0 <= rx;
            rx_d1 <= rx_d0;
            rx_d2 <= rx_d1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_state <= 2'd0;
            rx_cnt <= 13'd0;
            rx_bit_cnt <= 4'd0;
            rx_shift <= 8'd0;
            rx_data <= 8'd0;
            rx_ready_pulse <= 1'b0;
        end
        else begin
            rx_ready_pulse <= 1'b0;
            case(rx_state)
                2'd0: begin
                    if(rx_negedge) begin
                        rx_state <= 2'd1;
                        rx_cnt <= BAUD_DIV >> 1;
                        rx_bit_cnt <= 4'd0;
                    end
                end
                2'd1: begin
                    if(rx_cnt == BAUD_DIV - 1) begin
                        rx_cnt <= 13'd0;
                        rx_state <= 2'd2;
                    end
                    else
                        rx_cnt <= rx_cnt + 13'd1;
                end
                2'd2: begin
                    if(rx_cnt == BAUD_DIV - 1) begin
                        rx_cnt <= 13'd0;
                        rx_shift <= {rx_d2, rx_shift[7:1]};
                        if(rx_bit_cnt == 4'd7)
                            rx_state <= 2'd3;
                        else
                            rx_bit_cnt <= rx_bit_cnt + 4'd1;
                    end
                    else
                        rx_cnt <= rx_cnt + 13'd1;
                end
                2'd3: begin
                    if(rx_cnt == BAUD_DIV - 1) begin
                        rx_cnt <= 13'd0;
                        rx_state <= 2'd0;
                        rx_data <= rx_shift;
                        rx_ready_pulse <= 1'b1;
                    end
                    else begin
                        rx_cnt <= rx_cnt + 13'd1;
                    end
                end
                default: rx_state <= 2'd0;
            endcase
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_ready <= 1'b0;
            rx_ready_cnt <= 16'd0;
        end
        else begin
            if (rx_ready_pulse) begin
                rx_ready <= 1'b1;
                rx_ready_cnt <= 16'd0;
            end
            else if (rx_ready) begin
                if (rx_ready_cnt < BAUD_DIV - 1) begin
                    rx_ready_cnt <= rx_ready_cnt + 16'd1;
                end
                else begin
                    rx_ready <= 1'b0;
                end
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_state <= 4'd0;
            tx_busy <= 1'b0;
            tx_cnt <= 13'd0;
            tx_bit_cnt <= 4'd0;
            tx_shift <= 10'b11_1111_1111;
            tx <= 1'b1;
        end
        else begin
            case(tx_state)
                4'd0: begin
                    tx_busy <= 1'b0;
                    if(tx_start) begin
                        tx_shift <= {1'b1, tx_data, 1'b0};
                        tx_state <= 4'd1;
                        tx_cnt <= 13'd0;
                        tx_bit_cnt <= 4'd0;
                        tx_busy <= 1'b1;
                    end
                end
                4'd1: begin
                    if(tx_cnt == BAUD_DIV - 1) begin
                        tx_cnt <= 13'd0;
                        tx <= tx_shift[0];
                        tx_shift <= {1'b1, tx_shift[9:1]};
                        if(tx_bit_cnt == 4'd9)
                            tx_state <= 4'd0;
                        else
                            tx_bit_cnt <= tx_bit_cnt + 4'd1;
                    end
                    else
                        tx_cnt <= tx_cnt + 13'd1;
                end
                default: tx_state <= 4'd0;
            endcase
        end
    end

endmodule
