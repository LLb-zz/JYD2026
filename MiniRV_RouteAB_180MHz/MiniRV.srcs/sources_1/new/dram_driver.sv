`timescale 1ns / 1ps

// 同步数据 RAM 驱动。
// 这里继续使用 RTL 推断 BRAM，不再依赖旧的 DRAM IP。脚本会把 coe/srcN/dram.coe
// 转换成 dram_init.mem，Vivado 综合时把该文件内容写入 bitstream 的 BRAM INIT。
module dram_driver #(
    parameter INIT_FILE = "dram_init.mem"
)(
    input  logic         clk,
    input  logic [17:0]  perip_addr,
    input  logic [31:0]  perip_wdata,
    input  logic [1:0]   perip_mask,
    input  logic         dram_wen,
    output logic [31:0]  perip_rdata
);
    (* max_fanout = 16 *) logic [15:0] req_addr_q;
    logic [ 1:0] req_offset_q;
    logic [ 1:0] req_mask_q;
    logic [31:0] req_wdata_q;
    logic        req_wen_q;
    logic [ 1:0] offset_q;
    logic [ 1:0] mask_q;
    logic [31:0] read_word_q;

    // 64K x 32 bit 数据存储器。Vivado 应综合为 Block RAM，避免 LUTRAM 高扇出读网。
    (* ram_style = "block" *) logic [31:0] ram [0:65535];

    integer init_idx;

    // 先整体清零，再加载测试数据。mem 文件可以只写有效前缀，未写到的位置保持 0。
    initial begin
        for (init_idx = 0; init_idx < 65536; init_idx = init_idx + 1) begin
            ram[init_idx] = 32'h0000_0000;
        end

        $readmemh(INIT_FILE, ram);
    end

    always_ff @(posedge clk) begin
        req_addr_q   <= perip_addr[17:2];
        req_offset_q <= perip_addr[1:0];
        req_mask_q   <= perip_mask;
        req_wdata_q  <= perip_wdata;
        req_wen_q    <= dram_wen;

        // The BRAM address pins are driven by this local request register.
        // CPU sends the request one cycle early, so the load latency is unchanged.
        read_word_q <= ram[req_addr_q];
        offset_q    <= req_offset_q;
        mask_q      <= req_mask_q;

        if (req_wen_q) begin
            unique case (req_mask_q)
                2'b10: begin
                    ram[req_addr_q] <= req_wdata_q;
                end
                2'b01: begin
                    if (req_offset_q[1]) begin
                        ram[req_addr_q][31:16] <= req_wdata_q[15:0];
                    end
                    else begin
                        ram[req_addr_q][15:0] <= req_wdata_q[15:0];
                    end
                end
                2'b00: begin
                    unique case (req_offset_q)
                        2'b00: ram[req_addr_q][ 7: 0] <= req_wdata_q[7:0];
                        2'b01: ram[req_addr_q][15: 8] <= req_wdata_q[7:0];
                        2'b10: ram[req_addr_q][23:16] <= req_wdata_q[7:0];
                        default: ram[req_addr_q][31:24] <= req_wdata_q[7:0];
                    endcase
                end
                default: begin
                    ram[req_addr_q] <= req_wdata_q;
                end
            endcase
        end
    end

    always_comb begin
        unique case (mask_q)
            2'b00: begin
                unique case (offset_q)
                    2'b00: perip_rdata = {24'b0, read_word_q[ 7: 0]};
                    2'b01: perip_rdata = {24'b0, read_word_q[15: 8]};
                    2'b10: perip_rdata = {24'b0, read_word_q[23:16]};
                    default: perip_rdata = {24'b0, read_word_q[31:24]};
                endcase
            end
            2'b01: begin
                if (offset_q[1]) begin
                    perip_rdata = {16'b0, read_word_q[31:16]};
                end
                else begin
                    perip_rdata = {16'b0, read_word_q[15:0]};
                end
            end
            default: begin
                perip_rdata = read_word_q;
            end
        endcase
    end

endmodule
