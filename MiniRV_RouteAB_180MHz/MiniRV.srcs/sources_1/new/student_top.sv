`timescale 1ns / 1ps

// student_top 把 CPU 核、指令 ROM 和 MMIO 外设桥封装在一起，
// 同时处理更快的 CPU 时钟域与 50MHz 平台时钟域之间的跨时钟问题。
module student_top#(
    parameter P_SW_CNT = 64,
    parameter P_LED_CNT = 32,
    parameter P_SEG_CNT = 40,
    parameter P_KEY_CNT = 8,
    parameter RESET_VAL = 32'h8000_0000
) (
    input  logic w_cpu_clk,
    input  logic w_clk_50Mhz,
    input  logic w_clk_rst,
    input  logic [P_KEY_CNT - 1:0] virtual_key,
    input  logic [P_SW_CNT - 1:0] virtual_sw,
    output logic [P_LED_CNT - 1:0] virtual_led,
    output logic [P_SEG_CNT - 1:0] virtual_seg
);

    logic [31:0] pc;
    logic [11:0] inst_addr;
    logic [31:0] instruction;
    (* ASYNC_REG = "TRUE" *) logic [P_KEY_CNT - 1:0] virtual_key_meta;
    logic [P_KEY_CNT - 1:0] virtual_key_sync;
    (* ASYNC_REG = "TRUE" *) logic [P_SW_CNT - 1:0] virtual_sw_meta;
    logic [P_SW_CNT - 1:0] virtual_sw_sync;
    logic [P_LED_CNT - 1:0] virtual_led_cpu;
    logic [P_SEG_CNT - 1:0] virtual_seg_cpu;
    (* ASYNC_REG = "TRUE" *) logic [P_LED_CNT - 1:0] virtual_led_meta;
    (* ASYNC_REG = "TRUE" *) logic [P_SEG_CNT - 1:0] virtual_seg_meta;

    logic [31:0] perip_addr;
    logic [31:0] perip_wdata;
    logic [31:0] perip_rdata;
    logic perip_wen;
    logic [1:0] perip_mask;
    logic [31:0] perip_req_addr;
    logic [31:0] perip_req_wdata;
    logic perip_req_wen;
    logic [1:0] perip_req_mask;

    logic [31:0] perf_cycle;
    logic [31:0] perf_instret;
    logic [31:0] perf_stall;
    logic [31:0] perf_load_stall;
    logic [31:0] perf_ctrl_stall;
    logic [31:0] perf_branch;
    logic [31:0] perf_branch_taken;
    logic [31:0] perf_jal;
    logic [31:0] perf_jalr;
    logic [31:0] perf_pred_taken;
    logic [31:0] perf_pred_miss;

    assign inst_addr = pc[13:2];
    assign perf_cycle        = 32'd0;
    assign perf_instret      = 32'd0;
    assign perf_stall        = 32'd0;
    assign perf_load_stall   = 32'd0;
    assign perf_ctrl_stall   = 32'd0;
    assign perf_branch       = 32'd0;
    assign perf_branch_taken = 32'd0;
    assign perf_jal          = 32'd0;
    assign perf_jalr         = 32'd0;
    assign perf_pred_taken   = 32'd0;
    assign perf_pred_miss    = 32'd0;

    // 数字孪生平台侧输入工作在 50MHz 域，因此在 CPU 采样前先做同步。
    always_ff @(posedge w_cpu_clk or posedge w_clk_rst) begin
        if (w_clk_rst) begin
            virtual_key_meta <= '0;
            virtual_key_sync <= '0;
            virtual_sw_meta  <= '0;
            virtual_sw_sync  <= '0;
        end
        else begin
            virtual_key_meta <= virtual_key;
            virtual_key_sync <= virtual_key_meta;
            virtual_sw_meta  <= virtual_sw;
            virtual_sw_sync  <= virtual_sw_meta;
        end
    end

    // LED/SEG 输出先在 CPU 域生成，再同步回平台时钟域，保证 UART 侧观察稳定。
    always_ff @(posedge w_clk_50Mhz or posedge w_clk_rst) begin
        if (w_clk_rst) begin
            virtual_led_meta <= '0;
            virtual_seg_meta <= '0;
            virtual_led      <= '0;
            virtual_seg      <= '0;
        end
        else begin
            virtual_led_meta <= virtual_led_cpu;
            virtual_seg_meta <= virtual_seg_cpu;
            virtual_led      <= virtual_led_meta;
            virtual_seg      <= virtual_seg_meta;
        end
    end

    // Core + IROM + perip_bridge 共同组成完整的 MiniRV SoC。
    myCPU #(
        .RESET_VAL(RESET_VAL)
    ) Core_cpu (
        .cpu_rst(w_clk_rst),
        .cpu_clk(w_cpu_clk),
        .irom_addr(pc),
        .irom_data(instruction),
        .perip_addr(perip_addr),
        .perip_wen(perip_wen),
        .perip_mask(perip_mask),
        .perip_wdata(perip_wdata),
        .perip_req_addr(perip_req_addr),
        .perip_req_wen(perip_req_wen),
        .perip_req_mask(perip_req_mask),
        .perip_req_wdata(perip_req_wdata),
        .perip_rdata(perip_rdata)
    );

    irom_driver #(
        .INIT_FILE("irom_init.mem")
    ) Mem_IROM (
        .a(inst_addr),
        .spo(instruction)
    );

    perip_bridge bridge_inst (
        .clk(w_cpu_clk),
        .cnt_clk(w_clk_50Mhz),
        .rst(w_clk_rst),
        .perip_addr(perip_addr),
        .perip_wdata(perip_wdata),
        .perip_wen(perip_wen),
        .perip_mask(perip_mask),
        .perip_req_addr(perip_req_addr),
        .perip_req_wdata(perip_req_wdata),
        .perip_req_wen(perip_req_wen),
        .perip_req_mask(perip_req_mask),
        .perip_rdata(perip_rdata),
        .perf_cycle(perf_cycle),
        .perf_instret(perf_instret),
        .perf_stall(perf_stall),
        .perf_load_stall(perf_load_stall),
        .perf_ctrl_stall(perf_ctrl_stall),
        .perf_branch(perf_branch),
        .perf_branch_taken(perf_branch_taken),
        .perf_jal(perf_jal),
        .perf_jalr(perf_jalr),
        .perf_pred_taken(perf_pred_taken),
        .perf_pred_miss(perf_pred_miss),
        .virtual_sw_input(virtual_sw_sync),
        .virtual_key_input(virtual_key_sync),
        .virtual_seg_output(virtual_seg_cpu),
        .virtual_led_output(virtual_led_cpu)
    );

endmodule

module irom_driver #(
    parameter INIT_FILE = "irom_init.mem"
)(
    input  logic [11:0] a,
    output logic [31:0] spo
);
    (* rom_style = "distributed" *) logic [31:0] rom [0:4095];

    integer init_idx;

    initial begin
        for (init_idx = 0; init_idx < 4096; init_idx = init_idx + 1) begin
            rom[init_idx] = 32'h0000_0013;
        end

        $readmemh(INIT_FILE, rom);
    end

    always_comb begin
        spo = rom[a];
    end
endmodule
