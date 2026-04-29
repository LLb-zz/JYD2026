`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// student_top 烟雾测试
//
// 这个 testbench 不再直接测顶层 UART / PLL，而是直接驱动 student_top。
// 这样可以快速确认：
// - CPU + IROM + perip_bridge 能否连通
// - virtual_led / virtual_seg 是否有输出
// - debug_wb_* 是否能正常观察到执行过程
//////////////////////////////////////////////////////////////////////////////////

module tb_miniRV_mem;
    logic        cpu_clk;
    logic        rst;
    logic [ 7:0] virtual_key;
    logic [63:0] virtual_sw;
    logic [31:0] virtual_led;
    logic [39:0] virtual_seg;

    initial begin
        cpu_clk = 1'b0;
    end

    always #5 cpu_clk = ~cpu_clk;

    initial begin
        rst         = 1'b1;
        virtual_key = '0;
        virtual_sw  = '0;

        #100;
        rst = 1'b0;

        #5000;
        $finish;
    end

    always_ff @(posedge cpu_clk) begin
        if (!rst && tb_cpu.Core_cpu.core_inst.debug_wb_have_inst) begin
            $display("[%0t] pc=%h wb_en=%b rd=%0d wb=%h",
                     $time,
                     tb_cpu.Core_cpu.core_inst.debug_wb_pc,
                     tb_cpu.Core_cpu.core_inst.debug_wb_ena,
                     tb_cpu.Core_cpu.core_inst.debug_wb_reg,
                     tb_cpu.Core_cpu.core_inst.debug_wb_value);
        end
    end

    student_top tb_cpu (
        .w_cpu_clk   (cpu_clk),
        .w_clk_50Mhz (cpu_clk),
        .w_clk_rst   (rst),
        .virtual_key (virtual_key),
        .virtual_sw  (virtual_sw),
        .virtual_led (virtual_led),
        .virtual_seg (virtual_seg)
    );
endmodule
