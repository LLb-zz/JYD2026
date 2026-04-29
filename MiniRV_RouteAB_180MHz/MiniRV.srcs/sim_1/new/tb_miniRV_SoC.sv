`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// miniRV_SoC 板级串口回传 testbench
//
// 目的：
// 1. 按官方模板 `tb_top.sv` 的协议驱动板级顶层
// 2. 先验证 UART + twin_controller 这条“结果记录链路”是否通
// 3. 如果 SW/KEY 回传正常但 LED/SEG 仍全零，则更像 CPU/MMIO/程序执行问题
//////////////////////////////////////////////////////////////////////////////////

module tb_miniRV_SoC;
    logic clk;
    logic serial_rx;
    wire  serial_tx;
    wire [31:0] virtual_led;
    wire [39:0] virtual_seg;

    reg [7:0] rx_bytes [0:17];
    integer j;

    miniRV_SoC uut (
        .i_sys_clk_p (clk),
        .i_sys_clk_n (~clk),
        .i_uart_rx   (serial_rx),
        .o_uart_tx   (serial_tx),
        .virtual_led (virtual_led),
        .virtual_seg (virtual_seg)
    );

    // 模板 testbench 也是 2.5ns 翻转一次，给差分输入送 200MHz，
    // 再由 PLL 产生板级逻辑使用的 50MHz。
    initial begin
        clk = 1'b0;
        forever #2.5 clk = ~clk;
    end

    initial begin
        serial_rx = 1'b1;
        #200;
    end

    task automatic uart_send_byte(input [7:0] data);
        integer i;
        begin
            serial_rx = 1'b0;
            #(104166);

            for (i = 0; i < 8; i = i + 1) begin
                serial_rx = data[i];
                #(104166);
            end

            serial_rx = 1'b1;
            #(104166);
        end
    endtask

    task automatic uart_receive_byte(output [7:0] data);
        integer i;
        begin
            wait (serial_tx == 1'b0);
            #(52083);

            for (i = 0; i < 8; i = i + 1) begin
                #(104166);
                data[i] = serial_tx;
            end

            #(104166);
        end
    endtask

    initial begin
        #1000;

        $display("==== send 0x00: should not trigger status upload ====");
        uart_send_byte(8'h00);
        fork
            begin : RX_MONITOR
                wait (serial_tx == 1'b0);
                $fatal(1, "Unexpected UART response after 0x00.");
            end
            begin : TIMEOUT
                #100000;
                disable RX_MONITOR;
                $display("PASS: 0x00 does not trigger status upload.");
            end
        join

        $display("==== set SW[0] = 1 via 0x81 ====");
        uart_send_byte(8'b1000_0001);
        #2000;

        $display("==== set SW[31] = 1 via 0xA0 ====");
        uart_send_byte(8'b1000_0001 + 8'd31);
        #2000;

        $display("==== set KEY[0] = 1 via 0xC1 ====");
        uart_send_byte(8'b1000_0000 + 8'd65);
        #2000;

        $display("==== send 0x80: read back 18 status bytes ====");
        uart_send_byte(8'h80);

        for (j = 0; j < 18; j = j + 1) begin
            uart_receive_byte(rx_bytes[j]);
            $display("RX[%0d] = %02x", j, rx_bytes[j]);
        end

        // 先检查模板协议链路是否通：key/sw 是否正确回传。
        assert(rx_bytes[5][0] === 1'b1)
            else $fatal(1, "KEY[0] did not loop back correctly.");
        assert(rx_bytes[6][0] === 1'b1)
            else $fatal(1, "SW[0] did not loop back correctly.");
        assert(rx_bytes[9][7] === 1'b1)
            else $fatal(1, "SW[31] did not loop back correctly.");

        $display("PASS: UART/twin_controller status loopback is working.");
        $display("SEG bytes  = %02x %02x %02x %02x %02x",
                 rx_bytes[4], rx_bytes[3], rx_bytes[2], rx_bytes[1], rx_bytes[0]);
        $display("LED bytes  = %02x %02x %02x %02x",
                 rx_bytes[17], rx_bytes[16], rx_bytes[15], rx_bytes[14]);
        $display("virtual_seg= %010h", virtual_seg);
        $display("virtual_led= %08h", virtual_led);

        if ((rx_bytes[0]  == 8'h00) &&
            (rx_bytes[1]  == 8'h00) &&
            (rx_bytes[2]  == 8'h00) &&
            (rx_bytes[3]  == 8'h00) &&
            (rx_bytes[4]  == 8'h00) &&
            (rx_bytes[14] == 8'h00) &&
            (rx_bytes[15] == 8'h00) &&
            (rx_bytes[16] == 8'h00) &&
            (rx_bytes[17] == 8'h00)) begin
            $display("WARNING: UART protocol is fine, but LED/SEG are still zero.");
            $display("WARNING: This usually points to CPU/MMIO/program execution not reaching the expected result write-back.");
        end
        else begin
            $display("INFO: LED/SEG already contain non-zero status bytes.");
        end

        $finish;
    end
endmodule
