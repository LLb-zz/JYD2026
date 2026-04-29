`timescale 1ns / 1ps

module twin_controller(
    input wire clk,
    input wire rst_n,
    input wire rx_ready,
    input wire [7:0] rx_data,
    output reg tx_start,
    output reg [7:0] tx_data,
    input wire tx_busy,
    output reg [63:0] sw,
    output reg [7:0] key,
    input wire [39:0] seg,
    input wire [31:0] led
);

    typedef enum reg [0:0] {
        IDLE = 1'd0,
        SEND = 1'd1
    } state_t;

    reg [4:0] send_cnt;
    reg [7:0] status_buffer[0:17];
    reg [7:0] tx_data_next;
    reg tx_start_next;
    state_t current_state;
    state_t next_state;
    reg tx_start_d;
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            current_state <= IDLE;
        else
            current_state <= next_state;
    end

    always @(*) begin
        next_state = current_state;
        tx_start_next = 1'b0;
        tx_data_next = tx_data;

        case (current_state)
            IDLE: begin
                if (rx_ready) begin
                    if (rx_data == 8'h80) begin
                        next_state = SEND;
                    end
                end
            end
            SEND: begin
                if (~tx_busy) begin
                    tx_data_next = status_buffer[send_cnt];
                    tx_start_next = 1'b1;
                    if (send_cnt == 5'd17)
                        next_state = IDLE;
                end
            end
            default: begin
                next_state = IDLE;
            end
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_start <= 1'b0;
            tx_data <= 8'd0;
        end
        else begin
            tx_start <= tx_start_next;
            tx_data <= tx_data_next;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            tx_start_d <= 1'b0;
        else
            tx_start_d <= tx_start;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            send_cnt <= 5'd0;
        end
        else if (current_state == IDLE) begin
            send_cnt <= 5'd0;
        end
        else if (current_state == SEND && tx_start && ~tx_start_d) begin
            send_cnt <= send_cnt + 5'd1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sw <= 64'd0;
            key <= 8'd0;
        end
        else if (rx_ready && rx_data != 8'h80 && rx_data != 8'h00) begin
            if (rx_data[6:0] <= 7'd64)
                sw[rx_data[6:0] - 1'b1] <= rx_data[7];
            else if (rx_data[6:0] <= 7'd72)
                key[rx_data[6:0] - 7'd65] <= rx_data[7];
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < 18; i = i + 1)
                status_buffer[i] <= 8'd0;
        end
        else if (rx_ready && rx_data == 8'h80 && current_state == IDLE) begin
            status_buffer[0]  <= seg[7:0];
            status_buffer[1]  <= seg[15:8];
            status_buffer[2]  <= seg[23:16];
            status_buffer[3]  <= seg[31:24];
            status_buffer[4]  <= seg[39:32];
            status_buffer[5]  <= key;
            status_buffer[6]  <= sw[7:0];
            status_buffer[7]  <= sw[15:8];
            status_buffer[8]  <= sw[23:16];
            status_buffer[9]  <= sw[31:24];
            status_buffer[10] <= sw[39:32];
            status_buffer[11] <= sw[47:40];
            status_buffer[12] <= sw[55:48];
            status_buffer[13] <= sw[63:56];
            status_buffer[14] <= led[7:0];
            status_buffer[15] <= led[15:8];
            status_buffer[16] <= led[23:16];
            status_buffer[17] <= led[31:24];
        end
    end

endmodule
