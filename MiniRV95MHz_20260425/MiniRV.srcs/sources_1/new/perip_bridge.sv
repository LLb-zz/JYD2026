`timescale 1ns / 1ps

// MMIO 外设桥，负责连接 CPU 流水线与板上可见外设，
// 同时暴露可选性能计数器，并转发对 DRAM 的访问。
module perip_bridge(
    input  logic         clk,
    input  logic         cnt_clk,
    input  logic         rst,
    input  logic [31:0]  perip_addr,
    input  logic [31:0]  perip_wdata,
    input  logic         perip_wen,
    input  logic [1:0]   perip_mask,
    output logic [31:0]  perip_rdata,
    input  logic [31:0]  perf_cycle,
    input  logic [31:0]  perf_instret,
    input  logic [31:0]  perf_stall,
    input  logic [31:0]  perf_load_stall,
    input  logic [31:0]  perf_ctrl_stall,
    input  logic [31:0]  perf_branch,
    input  logic [31:0]  perf_branch_taken,
    input  logic [31:0]  perf_jal,
    input  logic [31:0]  perf_jalr,
    input  logic [31:0]  perf_pred_taken,
    input  logic [31:0]  perf_pred_miss,
    input  logic [63:0]  virtual_sw_input,
    input  logic [7:0]   virtual_key_input,
    output logic [39:0]  virtual_seg_output,
    output logic [31:0]  virtual_led_output
);
    localparam logic [31:0] DRAM_ADDR_START = 32'h8010_0000;
    localparam logic [31:0] DRAM_ADDR_END   = 32'h8013_FFFF;
    localparam logic [31:0] SW0_ADDR        = 32'h8020_0000;
    localparam logic [31:0] SW1_ADDR        = 32'h8020_0004;
    localparam logic [31:0] KEY_ADDR        = 32'h8020_0010;
    localparam logic [31:0] SEG_ADDR        = 32'h8020_0020;
    localparam logic [31:0] LED_ADDR        = 32'h8020_0040;
    localparam logic [31:0] CNT_ADDR        = 32'h8020_0050;
    localparam logic [31:0] PERF_CYCLE_ADDR        = 32'h8020_0060;
    localparam logic [31:0] PERF_INSTRET_ADDR      = 32'h8020_0064;
    localparam logic [31:0] PERF_STALL_ADDR        = 32'h8020_0068;
    localparam logic [31:0] PERF_LOAD_STALL_ADDR   = 32'h8020_006C;
    localparam logic [31:0] PERF_CTRL_STALL_ADDR   = 32'h8020_0070;
    localparam logic [31:0] PERF_BRANCH_ADDR       = 32'h8020_0074;
    localparam logic [31:0] PERF_BRANCH_TAKEN_ADDR = 32'h8020_0078;
    localparam logic [31:0] PERF_JAL_ADDR          = 32'h8020_007C;
    localparam logic [31:0] PERF_JALR_ADDR         = 32'h8020_0080;
    localparam logic [31:0] PERF_PRED_TAKEN_ADDR   = 32'h8020_0084;
    localparam logic [31:0] PERF_PRED_MISS_ADDR    = 32'h8020_0088;

    logic [31:0] led_reg;
    logic [31:0] seg_wdata;
    logic [31:0] cnt_rdata;
    logic [31:0] mmio_rdata;
    logic [31:0] dram_rdata;
    logic [31:0] cnt_gray;
    (* ASYNC_REG = "TRUE" *) logic cnt_run_req_meta;
    (* ASYNC_REG = "TRUE" *) logic cnt_run_req_cnt;
    logic cnt_run_req_cpu;
    (* ASYNC_REG = "TRUE" *) logic [31:0] cnt_gray_meta;
    (* ASYNC_REG = "TRUE" *) logic [31:0] cnt_gray_sync;
    logic [39:0] seg_output;
    logic access_dram;

    function automatic logic [31:0] gray_to_binary(input logic [31:0] gray);
        integer idx;
        begin
            gray_to_binary[31] = gray[31];
            for (idx = 30; idx >= 0; idx = idx - 1) begin
                gray_to_binary[idx] = gray_to_binary[idx + 1] ^ gray[idx];
            end
        end
    endfunction

    assign access_dram = (perip_addr >= DRAM_ADDR_START) && (perip_addr <= DRAM_ADDR_END);

    // CPU 时钟域内的可写寄存器：LED、数码管和计时器控制。
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            led_reg   <= 32'h0;
            seg_wdata <= 32'h0;
            cnt_run_req_cpu <= 1'b0;
        end
        else if (perip_wen) begin
            case (perip_addr)
                LED_ADDR: led_reg   <= perip_wdata;
                SEG_ADDR: seg_wdata <= perip_wdata;
                CNT_ADDR: begin
                    if (perip_wdata == 32'h8000_0000) begin
                        cnt_run_req_cpu <= 1'b1;
                    end
                    else if (perip_wdata == 32'hFFFF_FFFF) begin
                        cnt_run_req_cpu <= 1'b0;
                    end
                end
                default: begin
                end
            endcase
        end
    end

    // 计时器启停请求需要跨到固定 50MHz 的计数器时钟域。
    always_ff @(posedge cnt_clk or posedge rst) begin
        if (rst) begin
            cnt_run_req_meta <= 1'b0;
            cnt_run_req_cnt  <= 1'b0;
        end
        else begin
            cnt_run_req_meta <= cnt_run_req_cpu;
            cnt_run_req_cnt  <= cnt_run_req_meta;
        end
    end

    // 计数器数值通过 Gray 码返回 CPU 时钟域，避免跨时钟时多个翻转位被同时采样。
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt_gray_meta <= 32'h0;
            cnt_gray_sync <= 32'h0;
        end
        else begin
            cnt_gray_meta <= cnt_gray;
            cnt_gray_sync <= cnt_gray_meta;
        end
    end

    // 只读 MMIO 空间，包括启用后的性能计数器寄存器。
    always_comb begin
        if (!perip_wen) begin
            case (perip_addr)
                SW0_ADDR:  mmio_rdata = virtual_sw_input[31:0];
                SW1_ADDR:  mmio_rdata = virtual_sw_input[63:32];
                KEY_ADDR:  mmio_rdata = {24'd0, virtual_key_input};
                SEG_ADDR:  mmio_rdata = seg_wdata;
                LED_ADDR:  mmio_rdata = led_reg;
                PERF_CYCLE_ADDR:        mmio_rdata = perf_cycle;
                PERF_INSTRET_ADDR:      mmio_rdata = perf_instret;
                PERF_STALL_ADDR:        mmio_rdata = perf_stall;
                PERF_LOAD_STALL_ADDR:   mmio_rdata = perf_load_stall;
                PERF_CTRL_STALL_ADDR:   mmio_rdata = perf_ctrl_stall;
                PERF_BRANCH_ADDR:       mmio_rdata = perf_branch;
                PERF_BRANCH_TAKEN_ADDR: mmio_rdata = perf_branch_taken;
                PERF_JAL_ADDR:          mmio_rdata = perf_jal;
                PERF_JALR_ADDR:         mmio_rdata = perf_jalr;
                PERF_PRED_TAKEN_ADDR:   mmio_rdata = perf_pred_taken;
                PERF_PRED_MISS_ADDR:    mmio_rdata = perf_pred_miss;
                default:   mmio_rdata = 32'hDEAD_BEEF;
            endcase
        end
        else begin
            mmio_rdata = 32'h0;
        end
    end

    always_comb begin
        cnt_rdata = gray_to_binary(cnt_gray_sync);
    end

    // 数码管编码由最近一次写入的 SEG 寄存器数值在本地生成。
    display_seg seg_driver (
        .clk(clk),
        .rst(rst),
        .s(seg_wdata),
        .seg1(seg_output[6:0]),
        .seg2(seg_output[16:10]),
        .seg3(seg_output[26:20]),
        .seg4(seg_output[36:30]),
        .ans({seg_output[39:38], seg_output[29:28], seg_output[19:18], seg_output[9:8]})
    );

    assign seg_output[7]  = 1'b0;
    assign seg_output[17] = 1'b0;
    assign seg_output[27] = 1'b0;
    assign seg_output[37] = 1'b0;

    dram_driver dram_driver_inst (
        .clk(clk),
        .perip_addr(perip_addr[17:0]),
        .perip_wdata(perip_wdata),
        .perip_mask(perip_mask),
        .dram_wen(perip_wen && access_dram),
        .perip_rdata(dram_rdata)
    );

    counter counter_inst (
        .clk(cnt_clk),
        .rst(rst),
        .start_i(cnt_run_req_cnt),
        .cnt_gray(cnt_gray)
    );

    // 通过简单的地址译码多路选择返回 DRAM/MMIO 读数据。
    assign perip_rdata =
        ({32{perip_addr == SW0_ADDR}} & mmio_rdata) |
        ({32{perip_addr == SW1_ADDR}} & mmio_rdata) |
        ({32{perip_addr == KEY_ADDR}} & mmio_rdata) |
        ({32{perip_addr == SEG_ADDR}} & mmio_rdata) |
        ({32{perip_addr == LED_ADDR}} & mmio_rdata) |
        ({32{access_dram}}            & dram_rdata) |
        ({32{perip_addr == CNT_ADDR}} & cnt_rdata) |
        ({32{perip_addr == PERF_CYCLE_ADDR}}        & mmio_rdata) |
        ({32{perip_addr == PERF_INSTRET_ADDR}}      & mmio_rdata) |
        ({32{perip_addr == PERF_STALL_ADDR}}        & mmio_rdata) |
        ({32{perip_addr == PERF_LOAD_STALL_ADDR}}   & mmio_rdata) |
        ({32{perip_addr == PERF_CTRL_STALL_ADDR}}   & mmio_rdata) |
        ({32{perip_addr == PERF_BRANCH_ADDR}}       & mmio_rdata) |
        ({32{perip_addr == PERF_BRANCH_TAKEN_ADDR}} & mmio_rdata) |
        ({32{perip_addr == PERF_JAL_ADDR}}          & mmio_rdata) |
        ({32{perip_addr == PERF_JALR_ADDR}}         & mmio_rdata) |
        ({32{perip_addr == PERF_PRED_TAKEN_ADDR}}   & mmio_rdata) |
        ({32{perip_addr == PERF_PRED_MISS_ADDR}}    & mmio_rdata);

    assign virtual_led_output = led_reg;
    assign virtual_seg_output = seg_output;

endmodule
