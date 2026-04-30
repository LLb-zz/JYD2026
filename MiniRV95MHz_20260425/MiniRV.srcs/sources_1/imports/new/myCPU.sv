`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// MiniRV 五级流水线 CPU 核心
//
// 流水级划分：
// IF  - 取指
// ID  - 译码 / 读寄存器
// EX  - 执行 / 分支判定
// MEM - 数据访存
// WB  - 写回 / 退休调试
//////////////////////////////////////////////////////////////////////////////////

module myCPU #(
    parameter DATAWIDTH = 32,
    parameter RESET_VAL = 32'h0000_0000,
    // 性能计数器用于分析瓶颈，但在强调时序的 bitstream 中默认关闭，
    // 避免计数器加法器占用本就紧张的主频余量。
    parameter bit ENABLE_PERF_COUNTERS = 1'b0,
    // 可选的 JALR 目标快速缓存，用于加速重复出现的间接跳转，
    // 但它会拉长重定向路径，所以保留为可开关配置。
    parameter bit ENABLE_JALR_TARGET_CACHE = 1'b0
)(
    input  logic         cpu_rst,
    input  logic         cpu_clk,

    output logic [31:0]  irom_addr,
    input  logic [31:0]  irom_rdata,

    output logic [31:0]  perip_addr,
    output logic         perip_wen,
    output logic [ 1:0]  perip_mask,
    output logic [31:0]  perip_wdata,
    input  logic [31:0]  perip_rdata,

    output logic [31:0]  perf_cycle,
    output logic [31:0]  perf_instret,
    output logic [31:0]  perf_stall,
    output logic [31:0]  perf_load_stall,
    output logic [31:0]  perf_ctrl_stall,
    output logic [31:0]  perf_branch,
    output logic [31:0]  perf_branch_taken,
    output logic [31:0]  perf_jal,
    output logic [31:0]  perf_jalr,
    output logic [31:0]  perf_pred_taken,
    output logic [31:0]  perf_pred_miss,

    output logic         debug_wb_have_inst,
    output logic [31:0]  debug_wb_pc,
    output logic         debug_wb_ena,
    output logic [ 4:0]  debug_wb_reg,
    output logic [31:0]  debug_wb_value
);
    localparam logic [6:0] OP_LOAD   = 7'b0000011;
    localparam logic [6:0] OP_OPIMM  = 7'b0010011;
    localparam logic [6:0] OP_AUIPC  = 7'b0010111;
    localparam logic [6:0] OP_STORE  = 7'b0100011;
    localparam logic [6:0] OP_OP     = 7'b0110011;
    localparam logic [6:0] OP_LUI    = 7'b0110111;
    localparam logic [6:0] OP_BRANCH = 7'b1100011;
    localparam logic [6:0] OP_JALR   = 7'b1100111;
    localparam logic [6:0] OP_JAL    = 7'b1101111;

    localparam logic [3:0] ALU_ADD  = 4'h0;
    localparam logic [3:0] ALU_SUB  = 4'h1;
    localparam logic [3:0] ALU_AND  = 4'h2;
    localparam logic [3:0] ALU_OR   = 4'h3;
    localparam logic [3:0] ALU_XOR  = 4'h4;
    localparam logic [3:0] ALU_SLL  = 4'h5;
    localparam logic [3:0] ALU_SRL  = 4'h6;
    localparam logic [3:0] ALU_SRA  = 4'h7;
    localparam logic [3:0] ALU_BEQ  = 4'h8;
    localparam logic [3:0] ALU_BNE  = 4'h9;
    localparam logic [3:0] ALU_BLT  = 4'hA;
    localparam logic [3:0] ALU_BGE  = 4'hB;
    localparam logic [3:0] ALU_SLT  = 4'hC;
    localparam logic [3:0] ALU_SLTU = 4'hD;
    localparam logic [3:0] ALU_BLTU = 4'hE;
    localparam logic [3:0] ALU_BGEU = 4'hF;

    localparam logic [1:0] WB_ALU = 2'b00;
    localparam logic [1:0] WB_MEM = 2'b01;
    localparam logic [1:0] WB_PC4 = 2'b10;
    localparam logic [1:0] WB_IMM = 2'b11;

    localparam logic [2:0] BR_NONE = 3'd0;
    localparam logic [2:0] BR_BEQ  = 3'd1;
    localparam logic [2:0] BR_BNE  = 3'd2;
    localparam logic [2:0] BR_BLT  = 3'd3;
    localparam logic [2:0] BR_BGE  = 3'd4;
    localparam logic [2:0] BR_BLTU = 3'd5;
    localparam logic [2:0] BR_BGEU = 3'd6;

    localparam logic [1:0] JMP_NONE = 2'd0;
    localparam logic [1:0] JMP_JAL  = 2'd1;
    localparam logic [1:0] JMP_JALR = 2'd2;

    localparam int BHT_INDEX_WIDTH = 6;
    localparam int BHT_ENTRIES     = 1 << BHT_INDEX_WIDTH;
    localparam int JALR_TARGET_INDEX_WIDTH = 2;
    localparam int JALR_TARGET_ENTRIES     = 1 << JALR_TARGET_INDEX_WIDTH;

    function automatic logic [31:0] gen_imm(input logic [31:0] instr);
        logic [6:0] opcode;
        begin
            opcode = instr[6:0];
            case (opcode)
                OP_LOAD,
                OP_OPIMM,
                OP_JALR:  gen_imm = {{20{instr[31]}}, instr[31:20]};
                OP_STORE: gen_imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
                OP_BRANCH: gen_imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
                OP_LUI,
                OP_AUIPC: gen_imm = {instr[31:12], 12'b0};
                OP_JAL:   gen_imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
                default:  gen_imm = 32'b0;
            endcase
        end
    endfunction

    function automatic logic [3:0] decode_alu_op(
        input logic [6:0] opcode,
        input logic [2:0] funct3,
        input logic       funct7_b5
    );
        begin
            decode_alu_op = ALU_ADD;
            case (opcode)
                OP_OP: begin
                    unique case ({funct7_b5, funct3})
                        4'b0_000: decode_alu_op = ALU_ADD;
                        4'b1_000: decode_alu_op = ALU_SUB;
                        4'b0_001: decode_alu_op = ALU_SLL;
                        4'b0_010: decode_alu_op = ALU_SLT;
                        4'b0_011: decode_alu_op = ALU_SLTU;
                        4'b0_100: decode_alu_op = ALU_XOR;
                        4'b0_101: decode_alu_op = ALU_SRL;
                        4'b1_101: decode_alu_op = ALU_SRA;
                        4'b0_110: decode_alu_op = ALU_OR;
                        4'b0_111: decode_alu_op = ALU_AND;
                        default:  decode_alu_op = ALU_ADD;
                    endcase
                end
                OP_OPIMM: begin
                    unique case (funct3)
                        3'b000: decode_alu_op = ALU_ADD;
                        3'b001: decode_alu_op = ALU_SLL;
                        3'b010: decode_alu_op = ALU_SLT;
                        3'b011: decode_alu_op = ALU_SLTU;
                        3'b100: decode_alu_op = ALU_XOR;
                        3'b101: decode_alu_op = funct7_b5 ? ALU_SRA : ALU_SRL;
                        3'b110: decode_alu_op = ALU_OR;
                        3'b111: decode_alu_op = ALU_AND;
                        default: decode_alu_op = ALU_ADD;
                    endcase
                end
                OP_LOAD,
                OP_STORE,
                OP_AUIPC,
                OP_JALR: begin
                    decode_alu_op = ALU_ADD;
                end
                OP_BRANCH: begin
                    unique case (funct3)
                        3'b000: decode_alu_op = ALU_BEQ;
                        3'b001: decode_alu_op = ALU_BNE;
                        3'b100: decode_alu_op = ALU_BLT;
                        3'b101: decode_alu_op = ALU_BGE;
                        3'b110: decode_alu_op = ALU_BLTU;
                        3'b111: decode_alu_op = ALU_BGEU;
                        default: decode_alu_op = ALU_BEQ;
                    endcase
                end
                default: begin
                    decode_alu_op = ALU_ADD;
                end
            endcase
        end
    endfunction

    function automatic logic [31:0] alu_exec(
        input logic [31:0] a,
        input logic [31:0] b,
        input logic [ 3:0] alu_op
    );
        logic signed [31:0] signed_a;
        logic signed [31:0] signed_b;
        begin
            signed_a = a;
            signed_b = b;

            unique case (alu_op)
                ALU_ADD:  alu_exec = a + b;
                ALU_SUB:  alu_exec = a - b;
                ALU_AND:  alu_exec = a & b;
                ALU_OR:   alu_exec = a | b;
                ALU_XOR:  alu_exec = a ^ b;
                ALU_SLL:  alu_exec = a << b[4:0];
                ALU_SRL:  alu_exec = a >> b[4:0];
                ALU_SRA:  alu_exec = signed_a >>> b[4:0];
                ALU_SLT:  alu_exec = {{31{1'b0}}, (signed_a < signed_b)};
                ALU_SLTU: alu_exec = {{31{1'b0}}, (a < b)};
                ALU_BEQ,
                ALU_BNE:  alu_exec = a - b;
                ALU_BLT:  alu_exec = {{31{1'b0}}, (signed_a < signed_b)};
                ALU_BGE:  alu_exec = {{31{1'b0}}, (signed_a >= signed_b)};
                ALU_BLTU: alu_exec = {{31{1'b0}}, (a < b)};
                ALU_BGEU: alu_exec = {{31{1'b0}}, (a >= b)};
                default:  alu_exec = 32'b0;
            endcase
        end
    endfunction

    function automatic logic branch_cmp(
        input logic [31:0] a,
        input logic [31:0] b,
        input logic [ 2:0] branch_type
    );
        logic signed [31:0] signed_a;
        logic signed [31:0] signed_b;
        begin
            signed_a = a;
            signed_b = b;

            unique case (branch_type)
                BR_BEQ:  branch_cmp = (a == b);
                BR_BNE:  branch_cmp = (a != b);
                BR_BLT:  branch_cmp = (signed_a < signed_b);
                BR_BGE:  branch_cmp = (signed_a >= signed_b);
                BR_BLTU: branch_cmp = (a < b);
                BR_BGEU: branch_cmp = (a >= b);
                default: branch_cmp = 1'b0;
            endcase
        end
    endfunction

    function automatic logic [1:0] decode_mask(input logic [2:0] funct3);
        begin
            unique case (funct3)
                3'b000,
                3'b100: decode_mask = 2'b00;
                3'b001,
                3'b101: decode_mask = 2'b01;
                default: decode_mask = 2'b10;
            endcase
        end
    endfunction

    function automatic logic [31:0] load_extend(
        input logic [31:0] raw_data,
        input logic [ 2:0] funct3
    );
        begin
            unique case (funct3)
                3'b000: load_extend = {{24{raw_data[7]}}, raw_data[7:0]};
                3'b001: load_extend = {{16{raw_data[15]}}, raw_data[15:0]};
                3'b010: load_extend = raw_data;
                3'b100: load_extend = {24'b0, raw_data[7:0]};
                3'b101: load_extend = {16'b0, raw_data[15:0]};
                default: load_extend = raw_data;
            endcase
        end
    endfunction

    logic [31:0] pc_reg;

    // 分支预测器状态：64 项 2 位饱和计数器 BHT。
    logic       bht_valid   [0:BHT_ENTRIES - 1];
    logic [1:0] bht_counter [0:BHT_ENTRIES - 1];
    integer     bht_reset_idx;
    // 已解析 JALR 目标的小型直接映射缓存。
    logic        jalr_target_valid [0:JALR_TARGET_ENTRIES - 1];
    logic [31:0] jalr_target_cache [0:JALR_TARGET_ENTRIES - 1];
    integer      jalr_target_reset_idx;

    // 流水寄存器：IF/ID、ID/EX、EX/MEM、MEM/WB。
    logic        if_id_valid;
    logic [31:0] if_id_pc;
    logic [31:0] if_id_instr;
    logic        if_id_pred_taken;
    logic [31:0] if_id_pred_target;

    logic        id_ex_valid;
    logic        id_ex_debug_inst;
    logic [31:0] id_ex_pc;
    logic [ 4:0] id_ex_rs1_addr;
    logic [ 4:0] id_ex_rs2_addr;
    logic [ 4:0] id_ex_rd_addr;
    logic [31:0] id_ex_rs1_data;
    logic [31:0] id_ex_rs2_data;
    logic [31:0] id_ex_imm;
    logic [ 2:0] id_ex_funct3;
    logic [ 3:0] id_ex_alu_op;
    logic [ 1:0] id_ex_wb_sel;
    logic [ 2:0] id_ex_branch_type;
    logic [ 1:0] id_ex_jump_type;
    logic        id_ex_reg_write;
    logic        id_ex_mem_read;
    logic        id_ex_mem_write;
    logic        id_ex_alu_src_imm;
    logic        id_ex_alu_src_pc;

    logic        ex_mem_valid;
    logic        ex_mem_debug_inst;
    logic [31:0] ex_mem_pc;
    logic [ 4:0] ex_mem_rd_addr;
    logic [ 4:0] ex_mem_rs2_addr;
    logic [31:0] ex_mem_alu_result;
    logic [31:0] ex_mem_store_data;
    logic [31:0] ex_mem_forward_value;
    logic [ 2:0] ex_mem_funct3;
    logic [ 1:0] ex_mem_wb_sel;
    logic        ex_mem_reg_write;
    logic        ex_mem_mem_read;
    logic        ex_mem_mem_write;

    logic        mem_wb_valid;
    logic        mem_wb_debug_inst;
    logic [31:0] mem_wb_pc;
    logic [ 4:0] mem_wb_rd_addr;
    logic [31:0] mem_wb_value;
    logic        mem_wb_reg_write;

    logic [ 6:0] id_opcode;
    logic [ 2:0] id_funct3;
    logic        id_funct7_b5;
    logic [ 4:0] id_rs1_addr;
    logic [ 4:0] id_rs2_addr;
    logic [ 4:0] id_rd_addr;
    logic [31:0] id_imm;
    logic [31:0] id_rs1_data;
    logic [31:0] id_rs2_data;
    logic [31:0] id_rs1_value;
    logic [31:0] id_rs2_value;
    logic [31:0] id_ctrl_rs1_value;
    logic [31:0] id_ctrl_rs2_value;
    logic [ 3:0] id_alu_op;
    logic [ 1:0] id_wb_sel;
    logic [ 2:0] id_branch_type;
    logic [ 1:0] id_jump_type;
    logic        id_reg_write;
    logic        id_mem_read;
    logic        id_mem_write;
    logic        id_alu_src_imm;
    logic        id_alu_src_pc;
    logic        id_uses_rs1;
    logic        id_uses_rs2;

    logic [31:0] ex_rs1_value;
    logic [31:0] ex_rs2_value;
    logic [31:0] ex_alu_src_a;
    logic [31:0] ex_alu_src_b;
    logic [31:0] ex_alu_result;
    logic [31:0] ex_pc_plus4;
    logic [31:0] ex_store_data;
    logic [31:0] ex_branch_target;
    logic [31:0] ex_forward_value;
    logic        ex_branch_taken;
    logic        ex_control_taken;

    logic [31:0] mem_load_data;
    logic [31:0] mem_store_data;
    logic [31:0] mem_wb_value_next;

    logic [ 6:0] if_opcode;
    logic [31:0] if_imm;
    logic [31:0] if_pc_plus4;
    logic [31:0] if_pred_target;
    logic [31:0] if_next_pc;
    logic        if_is_jal;
    logic        if_is_jalr;
    logic        if_is_branch;
    logic        if_pred_taken;
    logic        if_static_pred_taken;
    logic        if_branch_pred_taken;
    logic        if_jalr_pred_taken;
    logic [BHT_INDEX_WIDTH - 1:0] if_bht_index;
    logic [BHT_INDEX_WIDTH - 1:0] id_bht_index;
    logic [JALR_TARGET_INDEX_WIDTH - 1:0] if_jalr_target_index;
    logic [JALR_TARGET_INDEX_WIDTH - 1:0] id_jalr_target_index;

    logic        load_use_hazard;
    logic        id_ctrl_rs1_wait;
    logic        id_ctrl_rs2_wait;
    logic        id_ctrl_wait;
    logic        pipeline_stall;
    logic        wb_write_enable;
    logic        id_jal_taken;
    logic        id_jalr_taken;
    logic        id_branch_resolve;
    logic        id_jal_resolve;
    logic        id_jalr_resolve;
    logic        id_control_resolve;
    logic        id_branch_taken;
    logic        id_control_taken;
    logic [31:0] id_control_target;
    logic        id_actual_taken;
    logic [31:0] id_actual_target;
    logic [31:0] id_fallthrough_target;
    logic [31:0] id_jalr_target_raw;

    assign irom_addr = pc_reg;

    assign if_opcode      = irom_rdata[6:0];
    assign if_imm         = gen_imm(irom_rdata);
    assign if_pc_plus4    = pc_reg + 32'd4;
    assign if_is_jal      = (if_opcode == OP_JAL);
    assign if_is_jalr     = (if_opcode == OP_JALR);
    assign if_is_branch   = (if_opcode == OP_BRANCH);
    assign if_bht_index   = pc_reg[BHT_INDEX_WIDTH + 1:2];
    assign id_bht_index   = if_id_pc[BHT_INDEX_WIDTH + 1:2];
    assign if_jalr_target_index = pc_reg[JALR_TARGET_INDEX_WIDTH + 1:2];
    assign id_jalr_target_index = if_id_pc[JALR_TARGET_INDEX_WIDTH + 1:2];
    assign if_static_pred_taken = if_imm[31];
    // 分支在训练后使用动态预测；未命中表项时回退到“向后跳转预测为 taken”
    // 的静态策略。JAL 固定在 IF 级直接重定向；JALR 只有在可选目标缓存命中时
    // 才会在 IF 级提前重定向。
    assign if_branch_pred_taken =
        bht_valid[if_bht_index] ? bht_counter[if_bht_index][1] : if_static_pred_taken;
    assign if_jalr_pred_taken =
        ENABLE_JALR_TARGET_CACHE && if_is_jalr && jalr_target_valid[if_jalr_target_index];
    assign if_pred_target =
        if_jalr_pred_taken ? jalr_target_cache[if_jalr_target_index] : (pc_reg + if_imm);
    assign if_pred_taken  =
        if_is_jal ||
        (if_is_branch && if_branch_pred_taken) ||
        if_jalr_pred_taken;
    assign if_next_pc     = if_pred_taken ? if_pred_target : if_pc_plus4;

    assign id_opcode    = if_id_instr[6:0];
    assign id_funct3    = if_id_instr[14:12];
    assign id_funct7_b5 = if_id_instr[30];
    assign id_rs1_addr  = if_id_instr[19:15];
    assign id_rs2_addr  = if_id_instr[24:20];
    assign id_rd_addr   = if_id_instr[11:7];
    assign id_imm       = gen_imm(if_id_instr);

    assign wb_write_enable = mem_wb_valid && mem_wb_reg_write;

    RF #(
        .ADDR_WIDTH (5),
        .DATAWIDTH  (DATAWIDTH)
    ) rf_inst (
        .clk      (cpu_clk),
        .rst      (cpu_rst),
        .wen      (wb_write_enable),
        .waddr    (mem_wb_rd_addr),
        .wdata    (mem_wb_value),
        .rR1      (id_rs1_addr),
        .rR2      (id_rs2_addr),
        .rR1_data (id_rs1_data),
        .rR2_data (id_rs2_data)
    );

    always_comb begin
        id_alu_op      = ALU_ADD;
        id_wb_sel      = WB_ALU;
        id_branch_type = BR_NONE;
        id_jump_type   = JMP_NONE;
        id_reg_write   = 1'b0;
        id_mem_read    = 1'b0;
        id_mem_write   = 1'b0;
        id_alu_src_imm = 1'b0;
        id_alu_src_pc  = 1'b0;
        id_uses_rs1    = 1'b0;
        id_uses_rs2    = 1'b0;

        unique case (id_opcode)
            OP_LUI: begin
                id_wb_sel    = WB_IMM;
                id_reg_write = 1'b1;
            end
            OP_AUIPC: begin
                id_alu_op      = ALU_ADD;
                id_wb_sel      = WB_ALU;
                id_reg_write   = 1'b1;
                id_alu_src_imm = 1'b1;
                id_alu_src_pc  = 1'b1;
            end
            OP_JAL: begin
                id_wb_sel    = WB_PC4;
                id_jump_type = JMP_JAL;
                id_reg_write = 1'b1;
            end
            OP_JALR: begin
                id_alu_op      = ALU_ADD;
                id_wb_sel      = WB_PC4;
                id_jump_type   = JMP_JALR;
                id_reg_write   = 1'b1;
                id_alu_src_imm = 1'b1;
                id_uses_rs1    = 1'b1;
            end
            OP_BRANCH: begin
                unique case (id_funct3)
                    3'b000: id_branch_type = BR_BEQ;
                    3'b001: id_branch_type = BR_BNE;
                    3'b100: id_branch_type = BR_BLT;
                    3'b101: id_branch_type = BR_BGE;
                    3'b110: id_branch_type = BR_BLTU;
                    3'b111: id_branch_type = BR_BGEU;
                    default: id_branch_type = BR_NONE;
                endcase
                id_alu_op   = decode_alu_op(id_opcode, id_funct3, id_funct7_b5);
                id_uses_rs1 = 1'b1;
                id_uses_rs2 = 1'b1;
            end
            OP_LOAD: begin
                id_alu_op      = ALU_ADD;
                id_wb_sel      = WB_MEM;
                id_reg_write   = 1'b1;
                id_mem_read    = 1'b1;
                id_alu_src_imm = 1'b1;
                id_uses_rs1    = 1'b1;
            end
            OP_STORE: begin
                id_alu_op      = ALU_ADD;
                id_mem_write   = 1'b1;
                id_alu_src_imm = 1'b1;
                id_uses_rs1    = 1'b1;
                id_uses_rs2    = 1'b1;
            end
            OP_OPIMM: begin
                id_alu_op      = decode_alu_op(id_opcode, id_funct3, id_funct7_b5);
                id_wb_sel      = WB_ALU;
                id_reg_write   = 1'b1;
                id_alu_src_imm = 1'b1;
                id_uses_rs1    = 1'b1;
            end
            OP_OP: begin
                id_alu_op    = decode_alu_op(id_opcode, id_funct3, id_funct7_b5);
                id_wb_sel    = WB_ALU;
                id_reg_write = 1'b1;
                id_uses_rs1  = 1'b1;
                id_uses_rs2  = 1'b1;
            end
            default: begin
            end
        endcase
    end

    // 保持 load-use 为真实互锁；如果把 load 数据直接从 MEM 旁路到 EX，
    // 会把存储器读路径并入 ALU 关键路径，升频后更难通过时序。
    assign load_use_hazard =
        id_ex_valid && id_ex_mem_read && (id_ex_rd_addr != 5'd0) &&
        (
            (id_uses_rs1 && (id_ex_rd_addr == id_rs1_addr)) ||
            (id_uses_rs2 && !id_mem_write && (id_ex_rd_addr == id_rs2_addr))
        );

    assign id_jal_resolve    = if_id_valid && (id_jump_type == JMP_JAL);
    assign id_branch_resolve = if_id_valid && (id_branch_type != BR_NONE) && !id_ctrl_wait;
    assign id_jalr_resolve   = if_id_valid && (id_jump_type == JMP_JALR) && !id_ctrl_wait;
    assign id_jal_taken      = id_jal_resolve;

    assign id_rs1_value =
        (wb_write_enable && (mem_wb_rd_addr != 5'd0) && (mem_wb_rd_addr == id_rs1_addr)) ?
        mem_wb_value : id_rs1_data;

    assign id_rs2_value =
        (wb_write_enable && (mem_wb_rd_addr != 5'd0) && (mem_wb_rd_addr == id_rs2_addr)) ?
        mem_wb_value : id_rs2_data;

    // ID 级转发只用于提前完成 branch/JALR 判定；如果所需数据仍来自尚未返回
    // 的 load，则译码级必须等待，不能冒险继续前推。
    always_comb begin
        id_ctrl_rs1_value = id_rs1_value;
        id_ctrl_rs1_wait  = 1'b0;

        if (id_ex_valid && id_ex_reg_write && (id_ex_rd_addr != 5'd0) && (id_ex_rd_addr == id_rs1_addr)) begin
            if (id_ex_mem_read) begin
                id_ctrl_rs1_wait = 1'b1;
            end
            else begin
                id_ctrl_rs1_value = ex_forward_value;
            end
        end
        else if (ex_mem_valid && ex_mem_reg_write && (ex_mem_rd_addr != 5'd0) && (ex_mem_rd_addr == id_rs1_addr)) begin
            if (ex_mem_mem_read) begin
                id_ctrl_rs1_wait = 1'b1;
            end
            else begin
                id_ctrl_rs1_value = ex_mem_forward_value;
            end
        end
    end

    always_comb begin
        id_ctrl_rs2_value = id_rs2_value;
        id_ctrl_rs2_wait  = 1'b0;

        if (id_ex_valid && id_ex_reg_write && (id_ex_rd_addr != 5'd0) && (id_ex_rd_addr == id_rs2_addr)) begin
            if (id_ex_mem_read) begin
                id_ctrl_rs2_wait = 1'b1;
            end
            else begin
                id_ctrl_rs2_value = ex_forward_value;
            end
        end
        else if (ex_mem_valid && ex_mem_reg_write && (ex_mem_rd_addr != 5'd0) && (ex_mem_rd_addr == id_rs2_addr)) begin
            if (ex_mem_mem_read) begin
                id_ctrl_rs2_wait = 1'b1;
            end
            else begin
                id_ctrl_rs2_value = ex_mem_forward_value;
            end
        end
    end

    assign id_ctrl_wait =
        ((id_jump_type == JMP_JALR) && id_ctrl_rs1_wait) ||
        ((id_branch_type != BR_NONE) && (id_ctrl_rs1_wait || id_ctrl_rs2_wait));

    assign pipeline_stall  = load_use_hazard || id_ctrl_wait;
    assign id_branch_taken =
        id_branch_resolve &&
        branch_cmp(id_ctrl_rs1_value, id_ctrl_rs2_value, id_branch_type);
    assign id_jalr_taken   = id_jalr_resolve;
    assign id_jalr_target_raw = id_ctrl_rs1_value + id_imm;
    assign id_control_resolve =
        id_jal_resolve ||
        id_jalr_resolve ||
        id_branch_resolve;
    assign id_actual_taken =
        id_jal_taken ||
        id_jalr_taken ||
        id_branch_taken;
    assign id_actual_target =
        id_jalr_taken ? {id_jalr_target_raw[31:1], 1'b0} : (if_id_pc + id_imm);
    assign id_fallthrough_target = if_id_pc + 32'd4;
    assign id_control_taken =
        id_control_resolve &&
        (
            (id_actual_taken != if_id_pred_taken) ||
            (id_actual_taken && (id_actual_target != if_id_pred_target))
        );
    assign id_control_target =
        id_actual_taken ? id_actual_target : id_fallthrough_target;

    // EX 级转发处理普通 ALU 数据相关。load 不在这里旁路，因为数据真正可用
    // 的时间点在 MEM 级之后。
    always_comb begin
        ex_rs1_value = id_ex_rs1_data;
        ex_rs2_value = id_ex_rs2_data;

        if (ex_mem_valid && ex_mem_reg_write && !ex_mem_mem_read && (ex_mem_rd_addr != 5'd0) &&
            (ex_mem_rd_addr == id_ex_rs1_addr)) begin
            ex_rs1_value = ex_mem_forward_value;
        end
        else if (mem_wb_valid && mem_wb_reg_write && (mem_wb_rd_addr != 5'd0) &&
                 (mem_wb_rd_addr == id_ex_rs1_addr)) begin
            ex_rs1_value = mem_wb_value;
        end

        if (ex_mem_valid && ex_mem_reg_write && !ex_mem_mem_read && (ex_mem_rd_addr != 5'd0) &&
            (ex_mem_rd_addr == id_ex_rs2_addr)) begin
            ex_rs2_value = ex_mem_forward_value;
        end
        else if (mem_wb_valid && mem_wb_reg_write && (mem_wb_rd_addr != 5'd0) &&
                 (mem_wb_rd_addr == id_ex_rs2_addr)) begin
            ex_rs2_value = mem_wb_value;
        end
    end

    assign ex_alu_src_a   = id_ex_alu_src_pc ? id_ex_pc : ex_rs1_value;
    assign ex_alu_src_b   = id_ex_alu_src_imm ? id_ex_imm : ex_rs2_value;
    assign ex_alu_result  = alu_exec(ex_alu_src_a, ex_alu_src_b, id_ex_alu_op);
    assign ex_pc_plus4    = id_ex_pc + 32'd4;
    assign ex_store_data  = ex_rs2_value;
    assign ex_branch_taken = branch_cmp(ex_rs1_value, ex_rs2_value, id_ex_branch_type);
    assign ex_branch_target =
        (id_ex_jump_type == JMP_JALR) ? {ex_alu_result[31:1], 1'b0} : (id_ex_pc + id_ex_imm);

    always_comb begin
        unique case (id_ex_wb_sel)
            WB_ALU: ex_forward_value = ex_alu_result;
            WB_PC4: ex_forward_value = ex_pc_plus4;
            WB_IMM: ex_forward_value = id_ex_imm;
            default: ex_forward_value = ex_alu_result;
        endcase
    end

    assign ex_control_taken =
        id_ex_valid &&
        (
            (id_ex_jump_type == JMP_JALR) ||
            ((id_ex_branch_type != BR_NONE) && ex_branch_taken)
        );

    assign perip_addr  = ex_mem_alu_result;
    assign perip_wen   = ex_mem_valid && ex_mem_mem_write;
    assign perip_mask  = ex_mem_valid ? decode_mask(ex_mem_funct3) : 2'b10;
    assign perip_wdata = mem_store_data;

    assign mem_load_data    = load_extend(perip_rdata, ex_mem_funct3);
    // 专门的 load->store 转发可避免
    // “lw x5, ... ; sw x5, ...” 这类序列额外停顿，同时不把通用 load 路径拉进 EX。
    assign mem_store_data =
        (ex_mem_valid && ex_mem_mem_write &&
         mem_wb_valid && mem_wb_reg_write && (mem_wb_rd_addr != 5'd0) &&
         (mem_wb_rd_addr == ex_mem_rs2_addr)) ?
        mem_wb_value : ex_mem_store_data;
    assign mem_wb_value_next = (ex_mem_wb_sel == WB_MEM) ? mem_load_data : ex_mem_forward_value;

    // PC 重定向优先级：
    // 1. EX 级确认成立的控制流跳转
    // 2. ID 级预测修正 / 提前控制重定向
    // 3. 正常预测取指路径
    always_ff @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            pc_reg <= RESET_VAL;
        end
        else if (ex_control_taken) begin
            pc_reg <= ex_branch_target;
        end
        else if (id_control_taken) begin
            pc_reg <= id_control_target;
        end
        else if (!pipeline_stall) begin
            pc_reg <= if_next_pc;
        end
    end

    // BHT 在分支到达 ID 级且真实方向已经确定时进行训练更新。
    always_ff @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            for (bht_reset_idx = 0; bht_reset_idx < BHT_ENTRIES; bht_reset_idx = bht_reset_idx + 1) begin
                bht_valid[bht_reset_idx]   <= 1'b0;
                bht_counter[bht_reset_idx] <= 2'b01;
            end
        end
        else if (!ex_control_taken && id_branch_resolve) begin
            bht_valid[id_bht_index] <= 1'b1;

            if (!bht_valid[id_bht_index]) begin
                bht_counter[id_bht_index] <= id_branch_taken ? 2'b10 : 2'b01;
            end
            else if (id_branch_taken) begin
                if (bht_counter[id_bht_index] != 2'b11) begin
                    bht_counter[id_bht_index] <= bht_counter[id_bht_index] + 2'b01;
                end
            end
            else begin
                if (bht_counter[id_bht_index] != 2'b00) begin
                    bht_counter[id_bht_index] <= bht_counter[id_bht_index] - 2'b01;
                end
            end
        end
    end

    // 可选的 JALR 目标训练逻辑；当前强调时序的版本默认关闭。
    always_ff @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            for (jalr_target_reset_idx = 0; jalr_target_reset_idx < JALR_TARGET_ENTRIES; jalr_target_reset_idx = jalr_target_reset_idx + 1) begin
                jalr_target_valid[jalr_target_reset_idx] <= 1'b0;
                jalr_target_cache[jalr_target_reset_idx] <= 32'b0;
            end
        end
        else if (ENABLE_JALR_TARGET_CACHE && !ex_control_taken && id_jalr_resolve) begin
            jalr_target_valid[id_jalr_target_index] <= 1'b1;
            jalr_target_cache[id_jalr_target_index] <= id_actual_target;
        end
    end

    // 只要发生重定向，就清空 IF/ID，把错误路径上的指令变成气泡。
    always_ff @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            if_id_valid <= 1'b0;
            if_id_pc    <= 32'b0;
            if_id_instr <= 32'h0000_0013;
            if_id_pred_taken  <= 1'b0;
            if_id_pred_target <= 32'b0;
        end
        else if (ex_control_taken || id_control_taken) begin
            if_id_valid <= 1'b0;
            if_id_pc    <= 32'b0;
            if_id_instr <= 32'h0000_0013;
            if_id_pred_taken  <= 1'b0;
            if_id_pred_target <= 32'b0;
        end
        else if (!pipeline_stall) begin
            if_id_valid <= 1'b1;
            if_id_pc    <= pc_reg;
            if_id_instr <= irom_rdata;
            if_id_pred_taken  <= if_pred_taken;
            if_id_pred_target <= if_pred_target;
        end
    end

    // 发生停顿时，ID/EX 被强制写成气泡，让更年轻的指令停留在 IF/ID 等待。
    always_ff @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            id_ex_valid       <= 1'b0;
            id_ex_debug_inst  <= 1'b0;
            id_ex_pc          <= 32'b0;
            id_ex_rs1_addr    <= 5'b0;
            id_ex_rs2_addr    <= 5'b0;
            id_ex_rd_addr     <= 5'b0;
            id_ex_rs1_data    <= 32'b0;
            id_ex_rs2_data    <= 32'b0;
            id_ex_imm         <= 32'b0;
            id_ex_funct3      <= 3'b0;
            id_ex_alu_op      <= ALU_ADD;
            id_ex_wb_sel      <= WB_ALU;
            id_ex_branch_type <= BR_NONE;
            id_ex_jump_type   <= JMP_NONE;
            id_ex_reg_write   <= 1'b0;
            id_ex_mem_read    <= 1'b0;
            id_ex_mem_write   <= 1'b0;
            id_ex_alu_src_imm <= 1'b0;
            id_ex_alu_src_pc  <= 1'b0;
        end
        else if (ex_control_taken || pipeline_stall) begin
            id_ex_valid       <= 1'b0;
            id_ex_debug_inst  <= 1'b0;
            id_ex_pc          <= 32'b0;
            id_ex_rs1_addr    <= 5'b0;
            id_ex_rs2_addr    <= 5'b0;
            id_ex_rd_addr     <= 5'b0;
            id_ex_rs1_data    <= 32'b0;
            id_ex_rs2_data    <= 32'b0;
            id_ex_imm         <= 32'b0;
            id_ex_funct3      <= 3'b0;
            id_ex_alu_op      <= ALU_ADD;
            id_ex_wb_sel      <= WB_ALU;
            id_ex_branch_type <= BR_NONE;
            id_ex_jump_type   <= JMP_NONE;
            id_ex_reg_write   <= 1'b0;
            id_ex_mem_read    <= 1'b0;
            id_ex_mem_write   <= 1'b0;
            id_ex_alu_src_imm <= 1'b0;
            id_ex_alu_src_pc  <= 1'b0;
        end
        else begin
            id_ex_valid       <= if_id_valid;
            id_ex_debug_inst  <= if_id_valid && (if_id_instr != 32'h0000_0013);
            id_ex_pc          <= if_id_pc;
            id_ex_rs1_addr    <= id_rs1_addr;
            id_ex_rs2_addr    <= id_rs2_addr;
            id_ex_rd_addr     <= id_rd_addr;
            id_ex_rs1_data    <= id_rs1_value;
            id_ex_rs2_data    <= id_rs2_value;
            id_ex_imm         <= id_imm;
            id_ex_funct3      <= id_funct3;
            id_ex_alu_op      <= id_alu_op;
            id_ex_wb_sel      <= id_wb_sel;
            id_ex_branch_type <= (id_branch_type != BR_NONE) ? BR_NONE : id_branch_type;
            id_ex_jump_type   <= (id_jump_type == JMP_JALR) ? JMP_NONE : id_jump_type;
            id_ex_reg_write   <= id_reg_write;
            id_ex_mem_read    <= id_mem_read;
            id_ex_mem_write   <= id_mem_write;
            id_ex_alu_src_imm <= id_alu_src_imm;
            id_ex_alu_src_pc  <= id_alu_src_pc;
        end
    end

    // EX/MEM 和 MEM/WB 每拍推进；这里把存储器访问抽象成单周期 MEM 级。
    always_ff @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            ex_mem_valid         <= 1'b0;
            ex_mem_debug_inst    <= 1'b0;
            ex_mem_pc            <= 32'b0;
            ex_mem_rd_addr       <= 5'b0;
            ex_mem_rs2_addr      <= 5'b0;
            ex_mem_alu_result    <= 32'b0;
            ex_mem_store_data    <= 32'b0;
            ex_mem_forward_value <= 32'b0;
            ex_mem_funct3        <= 3'b0;
            ex_mem_wb_sel        <= WB_ALU;
            ex_mem_reg_write     <= 1'b0;
            ex_mem_mem_read      <= 1'b0;
            ex_mem_mem_write     <= 1'b0;
        end
        else begin
            ex_mem_valid         <= id_ex_valid;
            ex_mem_debug_inst    <= id_ex_debug_inst;
            ex_mem_pc            <= id_ex_pc;
            ex_mem_rd_addr       <= id_ex_rd_addr;
            ex_mem_rs2_addr      <= id_ex_rs2_addr;
            ex_mem_alu_result    <= ex_alu_result;
            ex_mem_store_data    <= ex_store_data;
            ex_mem_forward_value <= ex_forward_value;
            ex_mem_funct3        <= id_ex_funct3;
            ex_mem_wb_sel        <= id_ex_wb_sel;
            ex_mem_reg_write     <= id_ex_reg_write;
            ex_mem_mem_read      <= id_ex_mem_read;
            ex_mem_mem_write     <= id_ex_mem_write;
        end
    end

    always_ff @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            mem_wb_valid     <= 1'b0;
            mem_wb_debug_inst <= 1'b0;
            mem_wb_pc        <= 32'b0;
            mem_wb_rd_addr   <= 5'b0;
            mem_wb_value     <= 32'b0;
            mem_wb_reg_write <= 1'b0;
        end
        else begin
            mem_wb_valid     <= ex_mem_valid;
            mem_wb_debug_inst <= ex_mem_debug_inst;
            mem_wb_pc        <= ex_mem_pc;
            mem_wb_rd_addr   <= ex_mem_rd_addr;
            mem_wb_value     <= mem_wb_value_next;
            mem_wb_reg_write <= ex_mem_reg_write;
        end
    end

    generate
        if (ENABLE_PERF_COUNTERS) begin : gen_perf_counters
            // 这些计数器通过 MMIO 暴露给软件，用于上板后的性能瓶颈分析。
            always_ff @(posedge cpu_clk or posedge cpu_rst) begin
                if (cpu_rst) begin
                    perf_cycle        <= 32'd0;
                    perf_instret      <= 32'd0;
                    perf_stall        <= 32'd0;
                    perf_load_stall   <= 32'd0;
                    perf_ctrl_stall   <= 32'd0;
                    perf_branch       <= 32'd0;
                    perf_branch_taken <= 32'd0;
                    perf_jal          <= 32'd0;
                    perf_jalr         <= 32'd0;
                    perf_pred_taken   <= 32'd0;
                    perf_pred_miss    <= 32'd0;
                end
                else begin
                    perf_cycle        <= perf_cycle + 32'd1;
                    perf_instret      <= perf_instret + {31'd0, (mem_wb_valid && mem_wb_debug_inst)};
                    perf_stall        <= perf_stall + {31'd0, pipeline_stall};
                    perf_load_stall   <= perf_load_stall + {31'd0, load_use_hazard};
                    perf_ctrl_stall   <= perf_ctrl_stall + {31'd0, id_ctrl_wait};
                    perf_branch       <= perf_branch + {31'd0, id_branch_resolve};
                    perf_branch_taken <= perf_branch_taken + {31'd0, id_branch_taken};
                    perf_jal          <= perf_jal + {31'd0, id_jal_resolve};
                    perf_jalr         <= perf_jalr + {31'd0, id_jalr_resolve};
                    perf_pred_taken   <= perf_pred_taken + {31'd0, (id_control_resolve && if_id_pred_taken)};
                    perf_pred_miss    <= perf_pred_miss + {31'd0, id_control_taken};
                end
            end
        end
        else begin : gen_perf_counters_off
            // 关闭 profiling 逻辑时仍将 MMIO 读值固定为 0，保证软件读取结果确定。
            always_comb begin
                perf_cycle        = 32'd0;
                perf_instret      = 32'd0;
                perf_stall        = 32'd0;
                perf_load_stall   = 32'd0;
                perf_ctrl_stall   = 32'd0;
                perf_branch       = 32'd0;
                perf_branch_taken = 32'd0;
                perf_jal          = 32'd0;
                perf_jalr         = 32'd0;
                perf_pred_taken   = 32'd0;
                perf_pred_miss    = 32'd0;
            end
        end
    endgenerate

    always_ff @(posedge cpu_clk or posedge cpu_rst) begin
        if (cpu_rst) begin
            debug_wb_have_inst <= 1'b0;
            debug_wb_pc        <= 32'b0;
            debug_wb_ena       <= 1'b0;
            debug_wb_reg       <= 5'b0;
            debug_wb_value     <= 32'b0;
        end
        else begin
            debug_wb_have_inst <= mem_wb_valid && mem_wb_debug_inst;
            debug_wb_pc        <= mem_wb_pc;
            debug_wb_ena       <= mem_wb_valid && mem_wb_debug_inst && mem_wb_reg_write;
            debug_wb_reg       <= mem_wb_rd_addr;
            debug_wb_value     <= mem_wb_value;
        end
    end
endmodule
