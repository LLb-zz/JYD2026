`timescale 1ns / 1ps

// MMIO/DRAM 外设桥。
// 提频版把 CPU 的 perip_* 请求视为 MEM1 阶段请求，并在桥内寄存一拍后返回数据。
// 这样 CPU 的 MEM2 阶段看到的是上一拍请求的读数据，避免 perip_addr 直接驱动
// 大量 MMIO 比较器和 DRAM 组合读网络。
module perip_bridge(
    input  logic         clk,
    input  logic         cnt_clk,
    input  logic         rst,
    input  logic [31:0]  perip_addr,
    input  logic [31:0]  perip_wdata,
    input  logic         perip_wen,
    input  logic [1:0]   perip_mask,
    input  logic [31:0]  perip_req_addr,
    input  logic [31:0]  perip_req_wdata,
    input  logic         perip_req_wen,
    input  logic [1:0]   perip_req_mask,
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
    localparam logic [13:0] DRAM_ADDR_TAG   = DRAM_ADDR_START[31:18];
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
    logic access_dram_early;
    logic        req_wen_q;
    logic        req_access_dram_q;
    logic        req_sw0_q;
    logic        req_sw1_q;
    logic        req_key_q;
    logic        req_seg_q;
    logic        req_led_q;
    logic        req_cnt_q;
    logic        req_perf_cycle_q;
    logic        req_perf_instret_q;
    logic        req_perf_stall_q;
    logic        req_perf_load_stall_q;
    logic        req_perf_ctrl_stall_q;
    logic        req_perf_branch_q;
    logic        req_perf_branch_taken_q;
    logic        req_perf_jal_q;
    logic        req_perf_jalr_q;
    logic        req_perf_pred_taken_q;
    logic        req_perf_pred_miss_q;

    function automatic logic [31:0] gray_to_binary(input logic [31:0] gray);
        integer idx;
        begin
            gray_to_binary[31] = gray[31];
            for (idx = 30; idx >= 0; idx = idx - 1) begin
                gray_to_binary[idx] = gray_to_binary[idx + 1] ^ gray[idx];
            end
        end
    endfunction

    assign access_dram = (perip_addr[31:18] == DRAM_ADDR_TAG);
    assign access_dram_early = (perip_req_addr[31:18] == DRAM_ADDR_TAG);

    // 请求译码寄存化：CPU 在 MEM1 发出的地址只在这里比较一次，
    // 下一拍 MEM2 直接用 one-hot 选择读数据，降低地址位高扇出。
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            req_wen_q               <= 1'b0;
            req_access_dram_q       <= 1'b0;
            req_sw0_q               <= 1'b0;
            req_sw1_q               <= 1'b0;
            req_key_q               <= 1'b0;
            req_seg_q               <= 1'b0;
            req_led_q               <= 1'b0;
            req_cnt_q               <= 1'b0;
            req_perf_cycle_q        <= 1'b0;
            req_perf_instret_q      <= 1'b0;
            req_perf_stall_q        <= 1'b0;
            req_perf_load_stall_q   <= 1'b0;
            req_perf_ctrl_stall_q   <= 1'b0;
            req_perf_branch_q       <= 1'b0;
            req_perf_branch_taken_q <= 1'b0;
            req_perf_jal_q          <= 1'b0;
            req_perf_jalr_q         <= 1'b0;
            req_perf_pred_taken_q   <= 1'b0;
            req_perf_pred_miss_q    <= 1'b0;
        end
        else begin
            req_wen_q               <= perip_wen;
            req_access_dram_q       <= access_dram;
            req_sw0_q               <= (perip_addr == SW0_ADDR);
            req_sw1_q               <= (perip_addr == SW1_ADDR);
            req_key_q               <= (perip_addr == KEY_ADDR);
            req_seg_q               <= (perip_addr == SEG_ADDR);
            req_led_q               <= (perip_addr == LED_ADDR);
            req_cnt_q               <= (perip_addr == CNT_ADDR);
            req_perf_cycle_q        <= (perip_addr == PERF_CYCLE_ADDR);
            req_perf_instret_q      <= (perip_addr == PERF_INSTRET_ADDR);
            req_perf_stall_q        <= (perip_addr == PERF_STALL_ADDR);
            req_perf_load_stall_q   <= (perip_addr == PERF_LOAD_STALL_ADDR);
            req_perf_ctrl_stall_q   <= (perip_addr == PERF_CTRL_STALL_ADDR);
            req_perf_branch_q       <= (perip_addr == PERF_BRANCH_ADDR);
            req_perf_branch_taken_q <= (perip_addr == PERF_BRANCH_TAKEN_ADDR);
            req_perf_jal_q          <= (perip_addr == PERF_JAL_ADDR);
            req_perf_jalr_q         <= (perip_addr == PERF_JALR_ADDR);
            req_perf_pred_taken_q   <= (perip_addr == PERF_PRED_TAKEN_ADDR);
            req_perf_pred_miss_q    <= (perip_addr == PERF_PRED_MISS_ADDR);
        end
    end

    // CPU 时钟域内的可写 MMIO 寄存器仍在请求拍完成写入。
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            led_reg   <= 32'h0;
            seg_wdata <= 32'h0;
            cnt_run_req_cpu <= 1'b0;
        end
        else if (perip_wen) begin
            unique case (perip_addr)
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

    // 计时器启停请求跨到固定 50MHz 的计数器时钟域。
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

    // 计数器数值通过 Gray 码返回 CPU 时钟域，避免跨时钟采样毛刺。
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

    always_comb begin
        cnt_rdata = gray_to_binary(cnt_gray_sync);
    end

    // MMIO 读数据按上一拍请求译码返回，和 DRAM 的一拍读延迟保持一致。
    always_comb begin
        if (req_wen_q) begin
            mmio_rdata = 32'h0;
        end
        else if (req_sw0_q) begin
            mmio_rdata = virtual_sw_input[31:0];
        end
        else if (req_sw1_q) begin
            mmio_rdata = virtual_sw_input[63:32];
        end
        else if (req_key_q) begin
            mmio_rdata = {24'd0, virtual_key_input};
        end
        else if (req_seg_q) begin
            mmio_rdata = seg_wdata;
        end
        else if (req_led_q) begin
            mmio_rdata = led_reg;
        end
        else if (req_perf_cycle_q) begin
            mmio_rdata = perf_cycle;
        end
        else if (req_perf_instret_q) begin
            mmio_rdata = perf_instret;
        end
        else if (req_perf_stall_q) begin
            mmio_rdata = perf_stall;
        end
        else if (req_perf_load_stall_q) begin
            mmio_rdata = perf_load_stall;
        end
        else if (req_perf_ctrl_stall_q) begin
            mmio_rdata = perf_ctrl_stall;
        end
        else if (req_perf_branch_q) begin
            mmio_rdata = perf_branch;
        end
        else if (req_perf_branch_taken_q) begin
            mmio_rdata = perf_branch_taken;
        end
        else if (req_perf_jal_q) begin
            mmio_rdata = perf_jal;
        end
        else if (req_perf_jalr_q) begin
            mmio_rdata = perf_jalr;
        end
        else if (req_perf_pred_taken_q) begin
            mmio_rdata = perf_pred_taken;
        end
        else if (req_perf_pred_miss_q) begin
            mmio_rdata = perf_pred_miss;
        end
        else begin
            mmio_rdata = 32'hDEAD_BEEF;
        end
    end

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

    dram_driver #(
        .INIT_FILE("dram_init.mem")
    ) dram_driver_inst (
        .clk(clk),
        .perip_addr(perip_req_addr[17:0]),
        .perip_wdata(perip_req_wdata),
        .perip_mask(perip_req_mask),
        .dram_wen(perip_req_wen && access_dram_early),
        .perip_rdata(dram_rdata)
    );

    counter counter_inst (
        .clk(cnt_clk),
        .rst(rst),
        .start_i(cnt_run_req_cnt),
        .cnt_gray(cnt_gray)
    );

    always_comb begin
        if (req_access_dram_q) begin
            perip_rdata = dram_rdata;
        end
        else if (req_cnt_q) begin
            perip_rdata = cnt_rdata;
        end
        else begin
            perip_rdata = mmio_rdata;
        end
    end

    assign virtual_led_output = led_reg;
    assign virtual_seg_output = seg_output;

endmodule
