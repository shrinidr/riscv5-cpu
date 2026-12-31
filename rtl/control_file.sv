`timescale 1ns / 1ps

module control_file #(
  parameter DATA_WIDTH = 32,
  parameter NUM_REGS = 32,
  parameter ADDR_WIDTH = 20  
)(
  input  wire clk,
  input  wire rst,
  output reg  error,
  output wire [NUM_REGS*DATA_WIDTH-1:0] registers,
  // Read address channel
  output wire [ADDR_WIDTH-1:0]  m_axi_araddr,
  output wire [2:0] m_axi_arprot,
  output wire m_axi_arvalid,
  input  wire m_axi_arready,
  // Read data channel
  input  wire [31:0] m_axi_rdata,
  input  wire [1:0] m_axi_rresp,
  input  wire m_axi_rvalid,
  output wire m_axi_rready,
  // Write address channel 
  output wire [ADDR_WIDTH-1:0] m_axi_awaddr,
  output wire [2:0] m_axi_awprot,
  output wire m_axi_awvalid,
  input  wire m_axi_awready,
  // Write data channel
  output wire [31:0] m_axi_wdata,
  output wire [3:0] m_axi_wstrb,
  output wire m_axi_wvalid,
  input  wire m_axi_wready,
  // Write response channel 
  input  wire [1:0] m_axi_bresp,
  input  wire m_axi_bvalid,
  output wire  m_axi_bready
);
  
  localparam READY = 4'd0;
  localparam FETCHING = 4'd1;
  localparam EXEC = 4'd2;
  localparam HALT = 4'd3;
  localparam LOAD_READY = 4'd4;
  localparam LOAD_FETCHING = 4'd5;
  localparam LOAD_END = 4'd6;
  localparam STORE_READY = 4'd7;
  localparam STORE_END = 4'd8;
  localparam BRANCH = 4'd9;

  localparam EBREAK = 32'h00100073;

  reg [ADDR_WIDTH-1:0] pc;
  reg [3:0] state;
  reg [31:0] instr;
  reg op_valid;
  reg is_load_instr;
  reg is_store_instr;
  reg is_branch_instr;

  wire [ADDR_WIDTH-1:0] load_addr;
  wire [ADDR_WIDTH-1:0] branch_target;
  wire branch_taken;

  // fetch from pc, except while requesting a load (word-aligned load address)
  assign m_axi_araddr = (state == LOAD_READY) ? {load_addr[ADDR_WIDTH-1:2], 2'b00} : pc;
  assign m_axi_arprot = 3'b000;
  assign m_axi_arvalid = (state == READY) || (state == LOAD_READY);
  assign m_axi_rready = 1'b1;

  reg awready_seen = 1'b0;
  reg wready_seen = 1'b0;

  assign m_axi_awaddr = {load_addr[ADDR_WIDTH-1:2], 2'b00};
  assign m_axi_awprot = 3'b000;
  assign m_axi_awvalid = (awready_seen == 1'b0) ? (state == STORE_READY) : 1'b0;
  assign m_axi_wvalid = (wready_seen == 1'b0) ? (state == STORE_READY) : 1'b0;
  assign m_axi_bready = (state == STORE_END);

  
  always @(posedge clk) begin
    if (rst) begin
      state <= READY;
      pc <= {ADDR_WIDTH{1'b0}};
      instr <= 32'd0;
      error <= 1'b0;
      awready_seen <= 1'b0;
      wready_seen <= 1'b0;
    end else begin
      case (state)
        READY: begin
          if (m_axi_arready)
            state <= FETCHING;
        end 

        FETCHING: begin
          if (m_axi_rvalid) begin
            instr <= m_axi_rdata;
            state <= EXEC;
          end
        end

        EXEC: begin
          if (instr == EBREAK) begin
            state <= HALT;                
          end else if (!op_valid) begin
            error <= 1'b1;                 
            state <= HALT;
          end else if (is_load_instr == 1'b1) begin 
            // if this was a load instr.
            state <= LOAD_READY;
          end else if (is_store_instr == 1'b1) begin
            state <= STORE_READY;
          end else if (is_branch_instr == 1'b1) begin
            state <= BRANCH;
          end else begin
            pc <= pc + 4;               
            state <= READY;
          end
        end

        LOAD_READY: begin
          if (m_axi_arready)
            state <= LOAD_FETCHING;
        end 

        LOAD_FETCHING:  begin
          if (m_axi_rvalid) begin
            // when in load_fetching state, w_data can be written.
            state <= LOAD_END;
          end
        end 

        LOAD_END: begin
          pc <= pc + 4;               
          state <= READY;
        end

        STORE_READY: begin 
          if (m_axi_awready) begin 
            awready_seen <= 1'b1;
          end
          if (m_axi_wready) begin
            wready_seen <= 1'b1;
          end
          // the two readys can arrive on the same cycle or different ones
          if ((awready_seen || m_axi_awready) && (wready_seen || m_axi_wready)) begin
            state <= STORE_END;
          end
        end

        STORE_END: begin
          if (m_axi_bvalid) begin
            awready_seen <= 1'b0;
            wready_seen <= 1'b0;
            pc <= pc + 4;
            state <= READY;
          end
        end

        BRANCH: begin
          pc <= branch_taken ? branch_target : pc + 4;
          state <= READY;
        end

        HALT: state <= HALT;

        default: state <= HALT;
      endcase
    end
  end
  

  // riscv opcodes
  localparam OP_R = 7'b0110011;
  localparam OP_I = 7'b0010011;
  localparam OP_LUI = 7'b0110111;
  localparam OP_LOAD = 7'b0000011;
  localparam OP_STORE = 7'b0100011;
  localparam OP_BRANCH = 7'b1100011;

  // alu control codes
  localparam ALU_XOR = 4'b0001;
  localparam ALU_AND = 4'b0010;
  localparam ALU_OR = 4'b0011;
  localparam ALU_SLL = 4'b0101;
  localparam ALU_SRL = 4'b0110;
  localparam ALU_SRA = 4'b1000;
  localparam ALU_ADD = 4'b1001;
  localparam ALU_SUB = 4'b1010;
  localparam ALU_EQ = 4'b1101;
  localparam ALU_LT_SIGNED = 4'b1110;


  wire [6:0] opcode = instr[6:0];
  wire [4:0] rd = instr[11:7];
  wire [2:0] funct3 = instr[14:12];
  wire [4:0] rs1 = instr[19:15];
  wire [4:0] rs2 = instr[24:20];
  wire [6:0] funct7 = instr[31:25];

  wire [DATA_WIDTH-1:0] imm_i = {{(DATA_WIDTH-12){instr[31]}}, instr[31:20]};
  wire [DATA_WIDTH-1:0] imm_u = {instr[31:12], 12'b0};
  wire [DATA_WIDTH-1:0] imm_s = {{(DATA_WIDTH-12){instr[31]}}, instr[31:25], instr[11:7]};
  wire [DATA_WIDTH-1:0] imm_b = {{(DATA_WIDTH-13){instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
 
  reg [3:0] alu_ctrl;
  reg is_shift;
  reg use_imm;
  reg is_lui;

  always @(*) begin
    alu_ctrl = ALU_ADD;
    op_valid = 1'b0;
    is_shift = 1'b0;
    use_imm  = 1'b0;
    is_lui = 1'b0;
    is_load_instr = 1'b0;
    is_store_instr = 1'b0;
    is_branch_instr = 1'b0;

    case (opcode)
      OP_R: begin
        case (funct3)
          3'h0: if (funct7 == 7'h00) begin alu_ctrl = ALU_ADD; op_valid = 1'b1; end
                else if (funct7 == 7'h20) begin alu_ctrl = ALU_SUB; op_valid = 1'b1; end
          3'h4: if (funct7 == 7'h00) begin alu_ctrl = ALU_XOR; op_valid = 1'b1; end
          3'h6: if (funct7 == 7'h00) begin alu_ctrl = ALU_OR;  op_valid = 1'b1; end
          3'h7: if (funct7 == 7'h00) begin alu_ctrl = ALU_AND; op_valid = 1'b1; end
          3'h1: if (funct7 == 7'h00) begin alu_ctrl = ALU_SLL; op_valid = 1'b1; is_shift = 1'b1; end
          3'h5: if (funct7 == 7'h00) begin alu_ctrl = ALU_SRL; op_valid = 1'b1; is_shift = 1'b1; end
                else if (funct7 == 7'h20) begin alu_ctrl = ALU_SRA; op_valid = 1'b1; is_shift = 1'b1; end
          default: op_valid = 1'b0;  
        endcase
      end

      OP_I: begin
        use_imm = 1'b1;
        case (funct3)
          3'h0: begin alu_ctrl = ALU_ADD; op_valid = 1'b1; end 
          3'h4: begin alu_ctrl = ALU_XOR; op_valid = 1'b1; end  
          3'h6: begin alu_ctrl = ALU_OR;  op_valid = 1'b1; end  
          3'h7: begin alu_ctrl = ALU_AND; op_valid = 1'b1; end  
          3'h1: if (funct7 == 7'h00) begin alu_ctrl = ALU_SLL; op_valid = 1'b1; is_shift = 1'b1; end 
          3'h5: if (funct7 == 7'h00) begin alu_ctrl = ALU_SRL; op_valid = 1'b1; is_shift = 1'b1; end 
                else if (funct7 == 7'h20) begin alu_ctrl = ALU_SRA; op_valid = 1'b1; is_shift = 1'b1; end 
          default: op_valid = 1'b0;  
        endcase
      end
      
      OP_LOAD: begin
        use_imm = 1'b1;
        is_load_instr = 1'b1;
        case (funct3)
          3'h0: begin alu_ctrl = ALU_ADD; op_valid = 1'b1; end 
          3'h1: begin alu_ctrl = ALU_ADD; op_valid = 1'b1; end  
          3'h2: begin alu_ctrl = ALU_ADD;  op_valid = 1'b1; end
          3'h5: begin alu_ctrl = ALU_ADD; op_valid = 1'b1; end  // lhu
          default: op_valid = 1'b0;
        endcase
      end

      OP_STORE: begin
        use_imm = 1'b1;
        is_store_instr = 1'b1;
        case (funct3)
          3'h0: begin alu_ctrl = ALU_ADD; op_valid = 1'b1; end 
          3'h1: begin alu_ctrl = ALU_ADD; op_valid = 1'b1; end  
          3'h2: begin alu_ctrl = ALU_ADD; op_valid = 1'b1; end  
          default: op_valid = 1'b0;
        endcase
      end

      OP_BRANCH: begin
        is_branch_instr = 1'b1;
        case (funct3)
          3'h0: begin alu_ctrl = ALU_EQ; op_valid = 1'b1; end
          3'h1: begin alu_ctrl = ALU_EQ; op_valid = 1'b1; end
          3'h4: begin alu_ctrl = ALU_LT_SIGNED; op_valid = 1'b1; end
          3'h5: begin alu_ctrl = ALU_LT_SIGNED; op_valid = 1'b1; end
          default: op_valid = 1'b0;
        endcase
      end

      OP_LUI: begin
        is_lui = 1'b1;
        op_valid = 1'b1;
      end
      default: op_valid = 1'b0;
    endcase
  end

  wire [DATA_WIDTH-1:0] rs1_data;
  wire [DATA_WIDTH-1:0] rs2_data;

  reg [31:0] store_wdata;
  reg [3:0]  store_wstrb;

  always @(*) begin
    case (funct3)
      3'h0: begin 
        store_wdata = {4{rs2_data[7:0]}};
        store_wstrb = 4'b0001 << load_addr[1:0];
      end
      3'h1: begin 
        store_wdata = {2{rs2_data[15:0]}};
        store_wstrb = load_addr[1] ? 4'b1100 : 4'b0011;
      end
      3'h2: begin 
        store_wdata = rs2_data;
        store_wstrb = 4'b1111;
      end
      default: begin
        store_wdata = 32'd0;
        store_wstrb = 4'b0000;
      end
    endcase
  end

  assign m_axi_wdata = store_wdata;
  assign m_axi_wstrb = store_wstrb;


  wire [DATA_WIDTH-1:0] alu_b_raw = use_imm ? (is_store_instr ? imm_s : imm_i) : rs2_data;
  wire [DATA_WIDTH-1:0] alu_b  = is_shift ? {{(DATA_WIDTH-5){1'b0}}, alu_b_raw[4:0]} : alu_b_raw;
  wire [DATA_WIDTH-1:0] alu_res;
  wire alu_err;

  reg [DATA_WIDTH-1:0] wb_data;
  reg [7:0]  load_byte;
  reg [15:0] load_half;

  always @(*) begin
    case (load_addr[1:0])
    // first 2 bits of the addr tell us which
    // byte out of the 4 returned is the one 
    // we are tryna read it.
      2'd0: load_byte = m_axi_rdata[7:0];
      2'd1: load_byte = m_axi_rdata[15:8];
      2'd2: load_byte = m_axi_rdata[23:16];
      2'd3: load_byte = m_axi_rdata[31:24];
    endcase
    // same for half
    load_half = load_addr[1] ? m_axi_rdata[31:16] : m_axi_rdata[15:0];

    if (is_load_instr) begin
      case (funct3)
        3'h0: wb_data = {{(DATA_WIDTH-8){load_byte[7]}}, load_byte};
        3'h1: wb_data = {{(DATA_WIDTH-16){load_half[15]}}, load_half};
        3'h2: wb_data = m_axi_rdata;
        3'h5: wb_data = {{(DATA_WIDTH-16){1'b0}}, load_half};  // lhu: zero-extend
        default: wb_data = {DATA_WIDTH{1'b0}};
      endcase
    end else if (is_lui) begin
      wb_data = imm_u;
    end else begin
      wb_data = alu_res;
    end
  end

  reg_file #(.DATA_WIDTH(DATA_WIDTH), .NUM_REGS(NUM_REGS)) rf (
     .clk(clk), .rst(rst),
    .write_en(((state == EXEC && !is_load_instr && !is_store_instr && !is_branch_instr) || (state == LOAD_FETCHING && is_load_instr && m_axi_rvalid)) && op_valid),
    .write_addr(rd),  .write_data(wb_data),
    .read_addr1(rs1), .read_data1(rs1_data),
    .read_addr2(rs2), .read_data2(rs2_data),
    .all_regs(registers)
  );

  alu_file #(.OPWIDTH(DATA_WIDTH)) alu_unit (
    .op1(rs1_data), .op2(alu_b), .control(alu_ctrl),
    .res(alu_res), .error(alu_err)
  );

  assign load_addr = alu_res[ADDR_WIDTH-1:0];
  // first bit of funct3 is 1 for bne and bge and bne/bge will be true when 
  // == and < are false respectively, so this works quite well.
  assign branch_taken = funct3[0] ? !alu_res[0] : alu_res[0];
  assign branch_target = pc + imm_b[ADDR_WIDTH-1:0];

endmodule