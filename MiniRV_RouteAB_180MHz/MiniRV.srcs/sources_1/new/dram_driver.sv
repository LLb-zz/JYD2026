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
    logic [15:0] dram_addr;
    logic [ 1:0] offset;
    logic [ 1:0] offset_q;
    logic [ 1:0] mask_q;
    logic [31:0] read_word_q;

    // 64K x 32 bit 数据存储器。Vivado 应综合为 Block RAM，避免 LUTRAM 高扇出读网。
    (* ram_style = "block" *) logic [31:0] ram [0:65535];

    integer init_idx;

    assign dram_addr = perip_addr[17:2];
    assign offset    = perip_addr[1:0];

    // 先整体清零，再加载测试数据。mem 文件可以只写有效前缀，未写到的位置保持 0。
    initial begin
        for (init_idx = 0; init_idx < 65536; init_idx = init_idx + 1) begin
            ram[init_idx] = 32'h0000_0000;
        end

        $readmemh(INIT_FILE, ram);
    end

    always_ff @(posedge clk) begin
        // 同步读：MEM1 给出地址，MEM2 取得上一拍读出的 32 位字。
        read_word_q <= ram[dram_addr];
        offset_q    <= offset;
        mask_q      <= perip_mask;

        if (dram_wen) begin
            unique case (perip_mask)
                2'b10: begin
                    ram[dram_addr] <= perip_wdata;
                end
                2'b01: begin
                    if (offset[1]) begin
                        ram[dram_addr][31:16] <= perip_wdata[15:0];
                    end
                    else begin
                        ram[dram_addr][15:0] <= perip_wdata[15:0];
                    end
                end
                2'b00: begin
                    unique case (offset)
                        2'b00: ram[dram_addr][ 7: 0] <= perip_wdata[7:0];
                        2'b01: ram[dram_addr][15: 8] <= perip_wdata[7:0];
                        2'b10: ram[dram_addr][23:16] <= perip_wdata[7:0];
                        default: ram[dram_addr][31:24] <= perip_wdata[7:0];
                    endcase
                end
                default: begin
                    ram[dram_addr] <= perip_wdata;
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
