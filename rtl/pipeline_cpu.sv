module pipeline_cpu (
  input  logic        clk,
  input  logic        rst_n,
  output logic        halted,

  input  logic [4:0]  dbg_reg_sel,
  output logic [31:0] dbg_reg_data,

  output logic [31:0] dbg_stall_count,
  output logic [31:0] dbg_flush_count
);

  localparam logic [3:0] OP_NOP  = 4'h0;
  localparam logic [3:0] OP_ADD  = 4'h1;
  localparam logic [3:0] OP_ADDI = 4'h2;
  localparam logic [3:0] OP_LW   = 4'h3;
  localparam logic [3:0] OP_SW   = 4'h4;
  localparam logic [3:0] OP_BEQ  = 4'h5;
  localparam logic [3:0] OP_JAL  = 4'h6;
  localparam logic [3:0] OP_HALT = 4'h7;

  function automatic logic [31:0] sext13(input logic [12:0] imm);
    sext13 = {{19{imm[12]}}, imm};
  endfunction

  logic [31:0] imem [0:255];

  function automatic logic [31:0] ENC_R(input logic [3:0] op, input logic [4:0] rd, rs1, rs2);
    ENC_R = {op, rd, rs1, rs2, 13'd0};
  endfunction

  function automatic logic [31:0] ENC_I(input logic [3:0] op, input logic [4:0] rd, rs1, input logic signed [12:0] imm);
    ENC_I = {op, rd, rs1, 5'd0, imm[12:0]};
  endfunction

  function automatic logic [31:0] ENC_S(input logic [3:0] op, input logic [4:0] rs2, rs1, input logic signed [12:0] imm);
    ENC_S = {op, 5'd0, rs1, rs2, imm[12:0]};
  endfunction

  function automatic logic [31:0] ENC_B(input logic [3:0] op, input logic [4:0] rs1, rs2, input logic signed [12:0] imm);
    ENC_B = {op, 5'd0, rs1, rs2, imm[12:0]};
  endfunction

  function automatic logic [31:0] ENC_HALT();
    ENC_HALT = {OP_HALT, 28'd0};
  endfunction

  initial begin : INIT_IMEM
    integer i;
    for (i = 0; i < 256; i++) imem[i] = 32'h0;

    imem[0]  = ENC_I(OP_ADDI, 5'd1, 5'd0, 13'sd5);   // r1=5
    imem[1]  = ENC_I(OP_ADDI, 5'd2, 5'd0, 13'sd7);   // r2=7
    imem[2]  = ENC_R(OP_ADD,  5'd3, 5'd1, 5'd2);     // r3=12 (forwarding)
    imem[3]  = ENC_S(OP_SW,   5'd3, 5'd0, 13'sd0);   // mem[0]=r3
    imem[4]  = ENC_I(OP_LW,   5'd4, 5'd0, 13'sd0);   // r4=mem[0]
    imem[5]  = ENC_R(OP_ADD,  5'd5, 5'd4, 5'd1);     // r5=r4+r1 (load-use stall)

    imem[6]  = ENC_B(OP_BEQ,  5'd5, 5'd5, 13'sd2);   // taken, flush next
    imem[7]  = ENC_I(OP_ADDI, 5'd6, 5'd0, 13'sd99);  // should be flushed
    imem[8]  = ENC_I(OP_ADDI, 5'd6, 5'd0, 13'sd1);   // target: r6=1
    imem[9]  = ENC_HALT();                           // halt
  end

  logic [31:0] dmem [0:255];
  initial begin : INIT_DMEM
    integer j;
    for (j = 0; j < 256; j++) dmem[j] = 32'h0;
  end

  logic [31:0] regs [0:31];
  integer r;

  assign dbg_reg_data = (dbg_reg_sel == 5'd0) ? 32'd0 : regs[dbg_reg_sel];

  logic        wb_we;
  logic [4:0]  wb_rd;
  logic [31:0] wb_wdata;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      for (r = 0; r < 32; r++) regs[r] <= 32'd0;
    end else begin
      if (wb_we && (wb_rd != 5'd0)) regs[wb_rd] <= wb_wdata;
      regs[0] <= 32'd0;
    end
  end

  // IF
  logic [31:0] pc_q, pc_d;
  logic [31:0] if_instr;
  assign if_instr = imem[pc_q[9:2]];

  // IF/ID
  logic        ifid_valid;
  logic [31:0] ifid_pc;
  logic [31:0] ifid_instr;

  // ID
  logic [3:0]  id_op;
  logic [4:0]  id_rd, id_rs1, id_rs2;
  logic [31:0] id_imm;
  logic [31:0] id_rs1_val, id_rs2_val;

  assign id_op  = ifid_instr[31:28];
  assign id_rd  = ifid_instr[27:23];
  assign id_rs1 = ifid_instr[22:18];
  assign id_rs2 = ifid_instr[17:13];
  assign id_imm = sext13(ifid_instr[12:0]);

  assign id_rs1_val = (id_rs1 == 5'd0) ? 32'd0 : regs[id_rs1];
  assign id_rs2_val = (id_rs2 == 5'd0) ? 32'd0 : regs[id_rs2];

  // ID/EX
  logic        idex_valid;
  logic [31:0] idex_pc;
  logic [3:0]  idex_op;
  logic [4:0]  idex_rd, idex_rs1, idex_rs2;
  logic [31:0] idex_imm;
  logic [31:0] idex_a, idex_b;

  // EX/MEM
  logic        exmem_valid;
  logic [3:0]  exmem_op;
  logic [4:0]  exmem_rd;
  logic [31:0] exmem_alu;
  logic [31:0] exmem_b_store;
  logic [31:0] exmem_pc_plus4;

  // MEM/WB
  logic        memwb_valid;
  logic [3:0]  memwb_op;
  logic [4:0]  memwb_rd;
  logic [31:0] memwb_alu;
  logic [31:0] memwb_load;
  logic [31:0] memwb_pc_plus4;

  // Hazards
  logic stall;

  logic ex_is_load;
  assign ex_is_load = idex_valid && (idex_op == OP_LW);

  logic id_uses_rs1, id_uses_rs2;
  always_comb begin
    id_uses_rs1 = 1'b0;
    id_uses_rs2 = 1'b0;
    unique case (id_op)
      OP_ADD:  begin id_uses_rs1 = 1'b1; id_uses_rs2 = 1'b1; end
      OP_ADDI: begin id_uses_rs1 = 1'b1; id_uses_rs2 = 1'b0; end
      OP_LW:   begin id_uses_rs1 = 1'b1; id_uses_rs2 = 1'b0; end
      OP_SW:   begin id_uses_rs1 = 1'b1; id_uses_rs2 = 1'b1; end
      OP_BEQ:  begin id_uses_rs1 = 1'b1; id_uses_rs2 = 1'b1; end
      default: begin id_uses_rs1 = 1'b0; id_uses_rs2 = 1'b0; end
    endcase
  end

  assign stall =
      ex_is_load &&
      (idex_rd != 5'd0) &&
      ifid_valid &&
      (
        (id_uses_rs1 && (id_rs1 == idex_rd)) ||
        (id_uses_rs2 && (id_rs2 == idex_rd))
      );

  // Forwarding into EX
  logic [31:0] ex_a, ex_b;

  function automatic logic [31:0] wb_value(
    input logic [3:0] op,
    input logic [31:0] alu,
    input logic [31:0] load,
    input logic [31:0] pc4
  );
    unique case (op)
      OP_LW:   wb_value = load;
      OP_JAL:  wb_value = pc4;
      default: wb_value = alu;
    endcase
  endfunction

  logic [31:0] memwb_wval;
  assign memwb_wval = wb_value(memwb_op, memwb_alu, memwb_load, memwb_pc_plus4);

  always_comb begin
    ex_a = idex_a;
    ex_b = idex_b;

    if (exmem_valid && (exmem_rd != 5'd0) && (exmem_rd == idex_rs1) && (exmem_op != OP_LW))
      ex_a = exmem_alu;
    if (exmem_valid && (exmem_rd != 5'd0) && (exmem_rd == idex_rs2) && (exmem_op != OP_LW))
      ex_b = exmem_alu;

    if (memwb_valid && (memwb_rd != 5'd0) && (memwb_rd == idex_rs1))
      ex_a = memwb_wval;
    if (memwb_valid && (memwb_rd != 5'd0) && (memwb_rd == idex_rs2))
      ex_b = memwb_wval;
  end

  // EX: ALU + branch/jump
  logic [31:0] ex_alu;
  logic        ex_take_branch;
  logic [31:0] ex_target_pc;
  logic [31:0] ex_pc_plus4;

  assign ex_pc_plus4 = idex_pc + 32'd4;

  always_comb begin
    ex_alu         = 32'd0;
    ex_take_branch = 1'b0;
    ex_target_pc   = 32'd0;

    unique case (idex_op)
      OP_ADD:  ex_alu = ex_a + ex_b;
      OP_ADDI: ex_alu = ex_a + idex_imm;
      OP_LW,
      OP_SW:   ex_alu = ex_a + idex_imm; // addr
      OP_BEQ: begin
        if (ex_a == ex_b) begin
          ex_take_branch = 1'b1;
          ex_target_pc   = idex_pc + (idex_imm <<< 2);
        end
      end
      OP_JAL: begin
        ex_take_branch = 1'b1;
        ex_target_pc   = idex_pc + (idex_imm <<< 2);
      end
      default: ;
    endcase
  end

  // MEM: store + load
  always_ff @(posedge clk) begin
    if (rst_n) begin
      if (exmem_valid && exmem_op == OP_SW)
        dmem[exmem_alu[9:2]] <= exmem_b_store;
    end
  end

  logic [31:0] mem_load_data;
  assign mem_load_data = (exmem_valid && exmem_op == OP_LW) ? dmem[exmem_alu[9:2]] : 32'd0;

  // WB select
  always_comb begin
    wb_we    = 1'b0;
    wb_rd    = memwb_rd;
    wb_wdata = 32'd0;

    if (memwb_valid) begin
      unique case (memwb_op)
        OP_ADD, OP_ADDI: begin wb_we = 1'b1; wb_wdata = memwb_alu; end
        OP_LW:           begin wb_we = 1'b1; wb_wdata = memwb_load; end
        OP_JAL:          begin wb_we = 1'b1; wb_wdata = memwb_pc_plus4; end
        default:         wb_we = 1'b0;
      endcase
    end
  end

  // PC next
  always_comb begin
    pc_d = pc_q + 32'd4;
    if (ex_take_branch && idex_valid) pc_d = ex_target_pc;
    if (stall) pc_d = pc_q;
  end

  // Sequential update
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      halted          <= 1'b0;
      dbg_stall_count <= 32'd0;
      dbg_flush_count <= 32'd0;

      pc_q <= 32'd0;

      ifid_valid <= 1'b0;
      ifid_pc    <= 32'd0;
      ifid_instr <= 32'd0;

      idex_valid <= 1'b0;
      idex_pc    <= 32'd0;
      idex_op    <= OP_NOP;
      idex_rd    <= 5'd0;
      idex_rs1   <= 5'd0;
      idex_rs2   <= 5'd0;
      idex_imm   <= 32'd0;
      idex_a     <= 32'd0;
      idex_b     <= 32'd0;

      exmem_valid    <= 1'b0;
      exmem_op       <= OP_NOP;
      exmem_rd       <= 5'd0;
      exmem_alu      <= 32'd0;
      exmem_b_store  <= 32'd0;
      exmem_pc_plus4 <= 32'd0;

      memwb_valid    <= 1'b0;
      memwb_op       <= OP_NOP;
      memwb_rd       <= 5'd0;
      memwb_alu      <= 32'd0;
      memwb_load     <= 32'd0;
      memwb_pc_plus4 <= 32'd0;

    end else begin
      if (stall) dbg_stall_count <= dbg_stall_count + 32'd1;

      pc_q <= pc_d;

      // IF/ID: flush on taken branch/jal
      if (ex_take_branch && idex_valid) begin
        dbg_flush_count <= dbg_flush_count + 32'd1;
        ifid_valid <= 1'b0;
        ifid_pc    <= 32'd0;
        ifid_instr <= 32'd0;
      end else if (!stall) begin
        ifid_valid <= 1'b1;
        ifid_pc    <= pc_q;
        ifid_instr <= if_instr;
      end

      // ID/EX: bubble on stall
      if (stall) begin
        idex_valid <= 1'b0;
        idex_op    <= OP_NOP;
        idex_rd    <= 5'd0;
        idex_rs1   <= 5'd0;
        idex_rs2   <= 5'd0;
        idex_pc    <= 32'd0;
        idex_imm   <= 32'd0;
        idex_a     <= 32'd0;
        idex_b     <= 32'd0;
      end else begin
        idex_valid <= ifid_valid;
        idex_pc    <= ifid_pc;
        idex_op    <= id_op;
        idex_rd    <= id_rd;
        idex_rs1   <= id_rs1;
        idex_rs2   <= id_rs2;
        idex_imm   <= id_imm;
        idex_a     <= id_rs1_val;
        idex_b     <= id_rs2_val;
      end

      // EX/MEM
      exmem_valid    <= idex_valid;
      exmem_op       <= idex_op;
      exmem_rd       <= idex_rd;
      exmem_alu      <= ex_alu;
      exmem_b_store  <= ex_b;
      exmem_pc_plus4 <= ex_pc_plus4;

      // MEM/WB
      memwb_valid    <= exmem_valid;
      memwb_op       <= exmem_op;
      memwb_rd       <= exmem_rd;
      memwb_alu      <= exmem_alu;
      memwb_load     <= mem_load_data;
      memwb_pc_plus4 <= exmem_pc_plus4;

      if (memwb_valid && memwb_op == OP_HALT) halted <= 1'b1;
    end
  end


`ifdef VERILATOR
`endif

`ifdef VERILATOR
initial begin
  // Enable tracing and dump everything under this module
end
`endif


`ifdef VERILATOR
`endif

`ifdef VERILATOR
initial begin
  // Enable tracing and dump everything under this module
end
`endif

endmodule
