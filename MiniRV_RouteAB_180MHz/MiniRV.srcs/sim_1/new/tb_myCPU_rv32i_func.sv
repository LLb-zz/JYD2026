`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// RV32I 37 条指令功能覆盖 testbench
//
// 验证思路：
// 1. 手工构造一段覆盖 37 条 RV32I 目标指令的程序
// 2. 用简化版 IROM 和 DRAM/MMIO 模型驱动新的 perip_* 总线接口
// 3. 用 debug_wb_* 接口检查每条退休指令对应的 PC 序列
// 4. 程序结束后检查寄存器堆和数据存储器最终状态
//////////////////////////////////////////////////////////////////////////////////

module tb_myCPU_rv32i_func;
    localparam int IROM_DEPTH     = 64;
    localparam int DRAM_DEPTH     = 256;
    localparam int EXPECTED_COUNT = 46;

    logic         cpu_rst;
    logic         cpu_clk;
    logic [31:0]  irom_addr;
    logic [31:0]  irom_rdata;
    logic [31:0]  perip_addr;
    logic         perip_wen;
    logic [ 1:0]  perip_mask;
    logic [31:0]  perip_wdata;
    logic [31:0]  perip_rdata;
    logic         debug_wb_have_inst;
    logic [31:0]  debug_wb_pc;
    logic         debug_wb_ena;
    logic [ 4:0]  debug_wb_reg;
    logic [31:0]  debug_wb_value;

    logic [31:0] instr_mem   [0:IROM_DEPTH - 1];
    logic [31:0] data_mem    [0:DRAM_DEPTH - 1];
    logic [31:0] expected_pc [0:EXPECTED_COUNT - 1];

    logic [31:0] raw_mem_word;
    logic [15:0] mem_word_idx;
    logic        mem_addr_valid;
    logic [ 1:0] mem_offset;
    logic [31:0] perip_rdata_next;
    logic [31:0] perip_rdata_q;

    integer i;
    integer retire_count;

    task automatic check_reg(input int idx, input logic [31:0] expected_value);
        assert(dut.rf_inst.reg_bank[idx] === expected_value)
            else $fatal(1, "Register x%0d mismatch: got %h expected %h",
                        idx, dut.rf_inst.reg_bank[idx], expected_value);
    endtask

    myCPU_core dut (
        .cpu_rst            (cpu_rst),
        .cpu_clk            (cpu_clk),
        .irom_addr          (irom_addr),
        .irom_rdata         (irom_rdata),
        .perip_addr         (perip_addr),
        .perip_wen          (perip_wen),
        .perip_mask         (perip_mask),
        .perip_wdata        (perip_wdata),
        .perip_rdata        (perip_rdata),
        .debug_wb_have_inst (debug_wb_have_inst),
        .debug_wb_pc        (debug_wb_pc),
        .debug_wb_ena       (debug_wb_ena),
        .debug_wb_reg       (debug_wb_reg),
        .debug_wb_value     (debug_wb_value)
    );

    initial begin
        cpu_clk = 1'b0;
    end

    always #5 cpu_clk = ~cpu_clk;

    // 取指模型：irom_addr 输出的是完整 PC，因此这里按字对齐后访问数组。
    always_comb begin
        if ($isunknown(irom_addr)) begin
            irom_rdata = 32'h0000_0013;
        end
        else if (irom_addr[31:2] < IROM_DEPTH) begin
            irom_rdata = instr_mem[irom_addr[31:2]];
        end
        else begin
            irom_rdata = 32'h0000_0013;
        end
    end

    // 测试程序仍然沿用原来的本地数据地址空间：
    // x1 = 0x4000 时映射到 data_mem[0]。
    always_comb begin
        mem_addr_valid = 1'b0;
        mem_word_idx   = 16'd0;
        mem_offset     = 2'b00;
        raw_mem_word   = 32'd0;

        if (!$isunknown(perip_addr)) begin
            mem_offset = perip_addr[1:0];
            if ((perip_addr[31:16] == 16'h0000) && (perip_addr[15:2] >= 14'h1000)) begin
                mem_word_idx = perip_addr[15:2] - 14'h1000;
                if (mem_word_idx < DRAM_DEPTH) begin
                    mem_addr_valid = 1'b1;
                    raw_mem_word   = data_mem[mem_word_idx];
                end
            end
        end
    end

    assign perip_rdata = perip_rdata_q;

    // 六级流水版外设总线是一拍响应：当前拍根据 perip_addr 组合出 next，
    // 下一拍再返回给 CPU 的 MEM2 阶段。
    always_comb begin
        if (!mem_addr_valid) begin
            perip_rdata_next = 32'd0;
        end
        else begin
            unique case (perip_mask)
                2'b00: begin
                    unique case (mem_offset)
                        2'b00: perip_rdata_next = {24'b0, raw_mem_word[7:0]};
                        2'b01: perip_rdata_next = {24'b0, raw_mem_word[15:8]};
                        2'b10: perip_rdata_next = {24'b0, raw_mem_word[23:16]};
                        default: perip_rdata_next = {24'b0, raw_mem_word[31:24]};
                    endcase
                end
                2'b01: begin
                    if (mem_offset[1]) begin
                        perip_rdata_next = {16'b0, raw_mem_word[31:16]};
                    end
                    else begin
                        perip_rdata_next = {16'b0, raw_mem_word[15:0]};
                    end
                end
                default: perip_rdata_next = raw_mem_word;
            endcase
        end
    end

    // 写模型同样和板级 dram_driver 保持一致。
    always_ff @(posedge cpu_clk) begin
        if (cpu_rst) begin
            perip_rdata_q <= 32'd0;
        end
        else begin
            perip_rdata_q <= perip_rdata_next;
        end

        if (!cpu_rst && perip_wen && mem_addr_valid) begin
            unique case (perip_mask)
                2'b10: data_mem[mem_word_idx] <= perip_wdata;
                2'b01: begin
                    if (mem_offset[1]) begin
                        data_mem[mem_word_idx] <= {perip_wdata[15:0], raw_mem_word[15:0]};
                    end
                    else begin
                        data_mem[mem_word_idx] <= {raw_mem_word[31:16], perip_wdata[15:0]};
                    end
                end
                2'b00: begin
                    unique case (mem_offset)
                        2'b00: data_mem[mem_word_idx] <= {raw_mem_word[31:8], perip_wdata[7:0]};
                        2'b01: data_mem[mem_word_idx] <= {raw_mem_word[31:16], perip_wdata[7:0], raw_mem_word[7:0]};
                        2'b10: data_mem[mem_word_idx] <= {raw_mem_word[31:24], perip_wdata[7:0], raw_mem_word[15:0]};
                        default: data_mem[mem_word_idx] <= {perip_wdata[7:0], raw_mem_word[23:0]};
                    endcase
                end
                default: data_mem[mem_word_idx] <= perip_wdata;
            endcase
        end
    end

    initial begin
        for (i = 0; i < IROM_DEPTH; i = i + 1) begin
            instr_mem[i] = 32'h0000_0013;
        end

        for (i = 0; i < DRAM_DEPTH; i = i + 1) begin
            data_mem[i] = 32'd0;
        end

        // 覆盖 37 条 RV32I 指令的测试程序。
        instr_mem[ 0] = 32'h000040b7; // lui   x1, 0x4
        instr_mem[ 1] = 32'h00001117; // auipc x2, 0x1
        instr_mem[ 2] = 32'hff800193; // addi  x3, x0, -8
        instr_mem[ 3] = 32'hfff1a213; // slti  x4, x3, -1
        instr_mem[ 4] = 32'h00103293; // sltiu x5, x0, 1
        instr_mem[ 5] = 32'h00324313; // xori  x6, x4, 3
        instr_mem[ 6] = 32'h00836393; // ori   x7, x6, 8
        instr_mem[ 7] = 32'h0063f413; // andi  x8, x7, 6
        instr_mem[ 8] = 32'h00341493; // slli  x9, x8, 3
        instr_mem[ 9] = 32'h0014d513; // srli  x10, x9, 1
        instr_mem[10] = 32'h4011d593; // srai  x11, x3, 1
        instr_mem[11] = 32'h00838633; // add   x12, x7, x8
        instr_mem[12] = 32'h408606b3; // sub   x13, x12, x8
        instr_mem[13] = 32'h00821733; // sll   x14, x4, x8
        instr_mem[14] = 32'h0001a7b3; // slt   x15, x3, x0
        instr_mem[15] = 32'h00303833; // sltu  x16, x0, x3
        instr_mem[16] = 32'h007648b3; // xor   x17, x12, x7
        instr_mem[17] = 32'h0084d933; // srl   x18, x9, x8
        instr_mem[18] = 32'h4041d9b3; // sra   x19, x3, x4
        instr_mem[19] = 32'h00446a33; // or    x20, x8, x4
        instr_mem[20] = 32'h00c3fab3; // and   x21, x7, x12
        instr_mem[21] = 32'h00c0a023; // sw    x12, 0(x1)
        instr_mem[22] = 32'h00709223; // sh    x7, 4(x1)
        instr_mem[23] = 32'h00608323; // sb    x6, 6(x1)
        instr_mem[24] = 32'h00608b03; // lb    x22, 6(x1)
        instr_mem[25] = 32'h0060cb83; // lbu   x23, 6(x1)
        instr_mem[26] = 32'h00409c03; // lh    x24, 4(x1)
        instr_mem[27] = 32'h0040dc83; // lhu   x25, 4(x1)
        instr_mem[28] = 32'h0000ad03; // lw    x26, 0(x1)
        instr_mem[29] = 32'h00308423; // sb    x3, 8(x1)
        instr_mem[30] = 32'h00808d83; // lb    x27, 8(x1)
        instr_mem[31] = 32'h0080ce03; // lbu   x28, 8(x1)
        instr_mem[32] = 32'h00b09523; // sh    x11, 10(x1)
        instr_mem[33] = 32'h00a09e83; // lh    x29, 10(x1)
        instr_mem[34] = 32'h00a0df03; // lhu   x30, 10(x1)
        instr_mem[35] = 32'h00520463; // beq   x4, x5, +8
        instr_mem[36] = 32'h06300f93; // addi  x31, x0, 99   (skipped)
        instr_mem[37] = 32'h00621463; // bne   x4, x6, +8
        instr_mem[38] = 32'h05800f93; // addi  x31, x0, 88   (skipped)
        instr_mem[39] = 32'h0001c463; // blt   x3, x0, +8
        instr_mem[40] = 32'h04d00f93; // addi  x31, x0, 77   (skipped)
        instr_mem[41] = 32'h00305463; // bge   x0, x3, +8
        instr_mem[42] = 32'h04200f93; // addi  x31, x0, 66   (skipped)
        instr_mem[43] = 32'h00306463; // bltu  x0, x3, +8
        instr_mem[44] = 32'h03700f93; // addi  x31, x0, 55   (skipped)
        instr_mem[45] = 32'h0001f463; // bgeu  x3, x0, +8
        instr_mem[46] = 32'h02c00f93; // addi  x31, x0, 44   (skipped)
        instr_mem[47] = 32'h00100f93; // addi  x31, x0, 1
        instr_mem[48] = 32'h008002ef; // jal   x5, +8
        instr_mem[49] = 32'h002f8f93; // addi  x31, x31, 2   (skipped)
        instr_mem[50] = 32'h004f8f93; // addi  x31, x31, 4
        instr_mem[51] = 32'h0e0e8367; // jalr  x6, 224(x29)
        instr_mem[52] = 32'h008f8f93; // addi  x31, x31, 8   (skipped)
        instr_mem[53] = 32'h00000013; // nop
        instr_mem[54] = 32'h00000013; // nop
        instr_mem[55] = 32'h010f8f93; // addi  x31, x31, 16

        expected_pc[ 0] = 32'h0000_0000;
        expected_pc[ 1] = 32'h0000_0004;
        expected_pc[ 2] = 32'h0000_0008;
        expected_pc[ 3] = 32'h0000_000c;
        expected_pc[ 4] = 32'h0000_0010;
        expected_pc[ 5] = 32'h0000_0014;
        expected_pc[ 6] = 32'h0000_0018;
        expected_pc[ 7] = 32'h0000_001c;
        expected_pc[ 8] = 32'h0000_0020;
        expected_pc[ 9] = 32'h0000_0024;
        expected_pc[10] = 32'h0000_0028;
        expected_pc[11] = 32'h0000_002c;
        expected_pc[12] = 32'h0000_0030;
        expected_pc[13] = 32'h0000_0034;
        expected_pc[14] = 32'h0000_0038;
        expected_pc[15] = 32'h0000_003c;
        expected_pc[16] = 32'h0000_0040;
        expected_pc[17] = 32'h0000_0044;
        expected_pc[18] = 32'h0000_0048;
        expected_pc[19] = 32'h0000_004c;
        expected_pc[20] = 32'h0000_0050;
        expected_pc[21] = 32'h0000_0054;
        expected_pc[22] = 32'h0000_0058;
        expected_pc[23] = 32'h0000_005c;
        expected_pc[24] = 32'h0000_0060;
        expected_pc[25] = 32'h0000_0064;
        expected_pc[26] = 32'h0000_0068;
        expected_pc[27] = 32'h0000_006c;
        expected_pc[28] = 32'h0000_0070;
        expected_pc[29] = 32'h0000_0074;
        expected_pc[30] = 32'h0000_0078;
        expected_pc[31] = 32'h0000_007c;
        expected_pc[32] = 32'h0000_0080;
        expected_pc[33] = 32'h0000_0084;
        expected_pc[34] = 32'h0000_0088;
        expected_pc[35] = 32'h0000_008c;
        expected_pc[36] = 32'h0000_0094;
        expected_pc[37] = 32'h0000_009c;
        expected_pc[38] = 32'h0000_00a4;
        expected_pc[39] = 32'h0000_00ac;
        expected_pc[40] = 32'h0000_00b4;
        expected_pc[41] = 32'h0000_00bc;
        expected_pc[42] = 32'h0000_00c0;
        expected_pc[43] = 32'h0000_00c8;
        expected_pc[44] = 32'h0000_00cc;
        expected_pc[45] = 32'h0000_00dc;

        retire_count = 0;
        cpu_rst      = 1'b1;

        #40;
        cpu_rst = 1'b0;
    end

    always @(posedge cpu_clk) begin
        if (!cpu_rst && debug_wb_have_inst) begin
            if (retire_count >= EXPECTED_COUNT) begin
                $fatal(1, "Unexpected extra instruction retired: pc=%h wb_en=%b rd=%0d wb=%h",
                       debug_wb_pc, debug_wb_ena, debug_wb_reg, debug_wb_value);
            end

            assert(debug_wb_pc === expected_pc[retire_count])
                else $fatal(1, "Retired PC mismatch at step %0d: got %h expected %h",
                            retire_count, debug_wb_pc, expected_pc[retire_count]);

            $display("[RETIRE %0d] pc=%h wb_en=%b rd=%0d wb=%h",
                     retire_count, debug_wb_pc, debug_wb_ena, debug_wb_reg, debug_wb_value);

            if (retire_count == EXPECTED_COUNT - 1) begin
                #1;
                check_reg( 1, 32'h0000_4000);
                check_reg( 2, 32'h0000_1004);
                check_reg( 3, 32'hffff_fff8);
                check_reg( 4, 32'h0000_0001);
                check_reg( 5, 32'h0000_00c4);
                check_reg( 6, 32'h0000_00d0);
                check_reg( 7, 32'h0000_000a);
                check_reg( 8, 32'h0000_0002);
                check_reg( 9, 32'h0000_0010);
                check_reg(10, 32'h0000_0008);
                check_reg(11, 32'hffff_fffc);
                check_reg(12, 32'h0000_000c);
                check_reg(13, 32'h0000_000a);
                check_reg(14, 32'h0000_0004);
                check_reg(15, 32'h0000_0001);
                check_reg(16, 32'h0000_0001);
                check_reg(17, 32'h0000_0006);
                check_reg(18, 32'h0000_0004);
                check_reg(19, 32'hffff_fffc);
                check_reg(20, 32'h0000_0003);
                check_reg(21, 32'h0000_0008);
                check_reg(22, 32'h0000_0002);
                check_reg(23, 32'h0000_0002);
                check_reg(24, 32'h0000_000a);
                check_reg(25, 32'h0000_000a);
                check_reg(26, 32'h0000_000c);
                check_reg(27, 32'hffff_fff8);
                check_reg(28, 32'h0000_00f8);
                check_reg(29, 32'hffff_fffc);
                check_reg(30, 32'h0000_fffc);
                check_reg(31, 32'h0000_0015);

                assert(data_mem[0] === 32'h0000_000c)
                    else $fatal(1, "Data memory[0] mismatch: got %h expected %h",
                                data_mem[0], 32'h0000_000c);
                assert(data_mem[1] === 32'h0002_000a)
                    else $fatal(1, "Data memory[1] mismatch: got %h expected %h",
                                data_mem[1], 32'h0002_000a);
                assert(data_mem[2] === 32'hfffc_00f8)
                    else $fatal(1, "Data memory[2] mismatch: got %h expected %h",
                                data_mem[2], 32'hfffc_00f8);

                $display("PASS: RV32I instruction coverage simulation completed successfully.");
                #20;
                $finish;
            end

            retire_count <= retire_count + 1;
        end
    end

    initial begin
        #5000;
        $fatal(1, "Simulation timeout before completing all checks.");
    end
endmodule
