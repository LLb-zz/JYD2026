`timescale 1ns / 1ps

// 板级顶层：在这里连接差分时钟输入、PLL、UART twin_controller 和学生 SoC。
module top(
    input  wire i_sys_clk_p,
    input  wire i_sys_clk_n,
    input  wire i_uart_rx,
    output wire o_uart_tx,
    output wire [31:0] virtual_led,
    output wire [39:0] virtual_seg
);
    wire w_clk_50Mhz;
    wire cpu_clk;
    wire w_clk_rst;

    wire [7:0] virtual_key;
    wire [63:0] virtual_sw;

    wire [7:0] rx_data;
    wire rx_ready;
    wire tx_start;
    wire [7:0] tx_data;
    wire tx_busy;

    pll pll_inst(
        .clk_in1_p(i_sys_clk_p),
        .clk_in1_n(i_sys_clk_n),
        .clk_out1(w_clk_50Mhz),
        .clk_out2(cpu_clk),
        .locked(w_clk_rst)
    );

    uart #(
        .CLK_FREQ(50_000_000),
        .BAUD_RATE(9_600)
    ) uart_inst(
        .clk(w_clk_50Mhz),
        .rst_n(w_clk_rst),
        .rx(i_uart_rx),
        .rx_data(rx_data),
        .rx_ready(rx_ready),
        .tx(o_uart_tx),
        .tx_data(tx_data),
        .tx_start(tx_start),
        .tx_busy(tx_busy)
    );

    twin_controller twin_controller_inst(
        .clk(w_clk_50Mhz),
        .rst_n(w_clk_rst),
        .rx_ready(rx_ready),
        .rx_data(rx_data),
        .tx_start(tx_start),
        .tx_data(tx_data),
        .tx_busy(tx_busy),
        .sw(virtual_sw),
        .key(virtual_key),
        .seg(virtual_seg),
        .led(virtual_led)
    );

    student_top student_top_inst(
        .w_cpu_clk(cpu_clk),
        .w_clk_50Mhz(w_clk_50Mhz),
        .w_clk_rst(~w_clk_rst),
        .virtual_key(virtual_key),
        .virtual_sw(virtual_sw),
        .virtual_led(virtual_led),
        .virtual_seg(virtual_seg)
    );

endmodule

module miniRV_SoC(
    input  wire i_sys_clk_p,
    input  wire i_sys_clk_n,
    input  wire i_uart_rx,
    output wire o_uart_tx,
    output wire [31:0] virtual_led,
    output wire [39:0] virtual_seg
);
    top top_inst(
        .i_sys_clk_p(i_sys_clk_p),
        .i_sys_clk_n(i_sys_clk_n),
        .i_uart_rx(i_uart_rx),
        .o_uart_tx(o_uart_tx),
        .virtual_led(virtual_led),
        .virtual_seg(virtual_seg)
    );
endmodule

module pll(
    input  wire clk_in1_p,
    input  wire clk_in1_n,
    output wire clk_out1,
    output wire clk_out2,
    output wire locked
);
    wire clk_in1_ibuf;
    wire clkfb;
    wire clkfb_buf;
    wire clk_out1_pll;
    wire clk_out2_pll;
    wire [15:0] do_unused;
    wire drdy_unused;
    wire locked_int;
    wire psdone_unused;

    IBUFDS clkin1_ibufgds (
        .O(clk_in1_ibuf),
        .I(clk_in1_p),
        .IB(clk_in1_n)
    );

    // 200MHz 差分输入时钟 -> 50MHz 平台时钟 + 150MHz CPU 时钟。
    // 本轮六级流水用于观察 150MHz 余量；平台计时器和 UART 仍固定在 50MHz。
    PLLE2_ADV #(
        .BANDWIDTH("OPTIMIZED"),
        .COMPENSATION("ZHOLD"),
        .STARTUP_WAIT("FALSE"),
        .DIVCLK_DIVIDE(2),
        .CLKFBOUT_MULT(9),
        .CLKFBOUT_PHASE(0.000),
        .CLKOUT0_DIVIDE(18),
        .CLKOUT0_PHASE(0.000),
        .CLKOUT0_DUTY_CYCLE(0.500),
        .CLKOUT1_DIVIDE(5),
        .CLKOUT1_PHASE(0.000),
        .CLKOUT1_DUTY_CYCLE(0.500),
        .CLKIN1_PERIOD(5.000)
    ) plle2_adv_inst (
        .CLKFBOUT(clkfb),
        .CLKOUT0(clk_out1_pll),
        .CLKOUT1(clk_out2_pll),
        .CLKOUT2(),
        .CLKOUT3(),
        .CLKOUT4(),
        .CLKOUT5(),
        .CLKFBIN(clkfb_buf),
        .CLKIN1(clk_in1_ibuf),
        .CLKIN2(1'b0),
        .CLKINSEL(1'b1),
        .DADDR(7'h0),
        .DCLK(1'b0),
        .DEN(1'b0),
        .DI(16'h0),
        .DO(do_unused),
        .DRDY(drdy_unused),
        .DWE(1'b0),
        .LOCKED(locked_int),
        .PWRDWN(1'b0),
        .RST(1'b0)
    );

    BUFG clkfb_bufg (
        .O(clkfb_buf),
        .I(clkfb)
    );

    BUFG clkout1_bufg (
        .O(clk_out1),
        .I(clk_out1_pll)
    );

    BUFG clkout2_bufg (
        .O(clk_out2),
        .I(clk_out2_pll)
    );

    assign locked = locked_int;
endmodule
