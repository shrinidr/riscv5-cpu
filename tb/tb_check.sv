
module cpu_bram_tb_check;

  localparam DW = 32;
  localparam NR = 32;
  localparam AW = 20;
  localparam MAX_BYTES = 4096;
  localparam EBREAK = 32'h00100073;
  localparam HALT = 4'd3;
  localparam TIMEOUT = 20000;         

  reg clk = 0;
  reg rst;                             
  reg loading;                         
  wire cpu_rst = rst | loading;        

  always #5 clk = ~clk;

  wire [AW-1:0] cpu_araddr;
  wire [2:0] cpu_arprot;
  wire  cpu_arvalid;
  wire  cpu_rready;

  wire axi_arready;
  wire [31:0] axi_rdata;
  wire [1:0] axi_rresp;
  wire axi_rvalid;

  reg  [AW-1:0] tb_awaddr  = 0;
  reg tb_awvalid = 0;
  reg [31:0] tb_wdata   = 0;
  reg  [3:0] tb_wstrb   = 0;
  reg  tb_wvalid  = 0;
  reg tb_bready  = 0;

  wire axi_awready;
  wire axi_wready;
  wire [1:0] axi_bresp;
  wire axi_bvalid;

  wire [AW-1:0] cpu_awaddr;
  wire cpu_awvalid;
  wire [31:0] cpu_wdata;
  wire [3:0] cpu_wstrb;
  wire cpu_wvalid;
  wire cpu_bready;

  wire cpu_error;
  wire [NR*DW-1:0] registers;

  control_file #(.DATA_WIDTH(DW), .NUM_REGS(NR), .ADDR_WIDTH(AW)) cpu (
    .clk(clk), .rst(cpu_rst),
    .error(cpu_error), .registers(registers),

    .m_axi_araddr (cpu_araddr), .m_axi_arprot (cpu_arprot),
    .m_axi_arvalid(cpu_arvalid), .m_axi_arready(axi_arready),
    .m_axi_rdata  (axi_rdata), .m_axi_rresp  (axi_rresp),
    .m_axi_rvalid (axi_rvalid), .m_axi_rready (cpu_rready),
 
    .m_axi_awaddr (cpu_awaddr), .m_axi_awprot (), .m_axi_awvalid(cpu_awvalid), .m_axi_awready(axi_awready),
    .m_axi_wdata (cpu_wdata), .m_axi_wstrb  (cpu_wstrb), .m_axi_wvalid (cpu_wvalid), .m_axi_wready (axi_wready),
    .m_axi_bresp (axi_bresp), .m_axi_bvalid(axi_bvalid), .m_axi_bready(cpu_bready)
  );

  axi_bram_lab3 imem (
    .s_axi_aclk (clk),
    .s_axi_aresetn(~rst),

    .s_axi_araddr (cpu_araddr),
    .s_axi_arprot (cpu_arprot),
    .s_axi_arvalid(cpu_arvalid & ~loading),
    .s_axi_arready(axi_arready),
    .s_axi_rdata (axi_rdata),
    .s_axi_rresp (axi_rresp),
    .s_axi_rvalid (axi_rvalid),
    .s_axi_rready (cpu_rready),

    .s_axi_awaddr (loading ? tb_awaddr : cpu_awaddr),
    .s_axi_awprot (3'b000),
    .s_axi_awvalid(loading ? tb_awvalid : cpu_awvalid),
    .s_axi_awready(axi_awready),
    .s_axi_wdata (loading ? tb_wdata : cpu_wdata),
    .s_axi_wstrb (loading ? tb_wstrb : cpu_wstrb),
    .s_axi_wvalid (loading ? tb_wvalid : cpu_wvalid),
    .s_axi_wready (axi_wready),
    .s_axi_bresp (axi_bresp),
    .s_axi_bvalid (axi_bvalid),
    .s_axi_bready (loading ? tb_bready : cpu_bready)
  );


  task axi_write(input [AW-1:0] addr, input [31:0] data);
    reg aw_done, w_done;
    begin
      @(negedge clk);
      tb_awaddr = addr;tb_awvalid = 1'b1;
      tb_wdata = data; tb_wstrb = 4'hF;  tb_wvalid = 1'b1;
      tb_bready = 1'b1;
      aw_done = 0; w_done = 0;
     
      while (!(aw_done && w_done)) begin
        @(posedge clk);
        if (tb_awvalid && axi_awready) aw_done = 1;
        if (tb_wvalid  && axi_wready)  w_done  = 1;
        #1;
        if (aw_done) tb_awvalid = 1'b0;
        if (w_done)  tb_wvalid  = 1'b0;
      end
      // write response
      do @(posedge clk); while (!axi_bvalid);
      #1 tb_bready = 1'b0;
      if (axi_bresp !== 2'b00)
        $display("warning: write to 0x%05h returned bresp=%b", addr, axi_bresp);
    end
  endtask


  reg [7:0] prog_bytes [0:MAX_BYTES-1];
  integer   i, num_words, cycles;

  reg [31:0] expected [0:NR-1];
  initial begin
    for (i = 0; i < NR; i = i + 1) expected[i] = 32'h0;
    expected[1] = 32'h43533339; expected[2] = 32'h3120436F;
    expected[3] = 32'h6D707574; expected[4] = 32'h65722061;
    expected[5] = 32'h6E64204D; expected[6] = 32'h656D6F72;
    expected[7] = 32'h79204172; expected[8] = 32'h63686F74;
    expected[9] = 32'h65637475; expected[10] = 32'h72657320;
    expected[11] = 32'h62792052; expected[12] = 32'h656E6174;
    expected[13] = 32'h6F204D61; expected[14] = 32'h6E637573;
    expected[15] = 32'h6F20616E; expected[16] = 32'h64205361;
    expected[17] = 32'h62726F6E; expected[18] = 32'h61204E65;
    expected[19] = 32'h756D616E;
  end

  function [31:0] reg_val(input integer idx);
    reg_val = registers[idx*DW +: DW];
  endfunction

  function [7:0] pc_char(input [7:0] c);
    pc_char = (c >= 8'h20 && c < 8'h7F) ? c : 8'h2E;
  endfunction

  integer fails;
  reg [31:0] v;

  initial begin
    fails  = 0;
    rst = 1'b1;
    loading = 1'b1;

    for (i = 0; i < MAX_BYTES; i = i + 1) prog_bytes[i] = 8'hxx;
    $readmemh("lab4_binary.hex", prog_bytes);
    num_words = 0;
    while (num_words*4 < MAX_BYTES && prog_bytes[num_words*4] !== 8'hxx)
      num_words = num_words + 1;
    if (num_words == 0) begin
      $display("ERROR: could not read lab4_binary.hex");
      $finish;
    end
    $display("Loaded %0d instructions from lab4_binary.hex", num_words);

    repeat (5) @(posedge clk);
    @(negedge clk) rst = 1'b0;
    repeat (5) @(posedge clk);


    for (i = 0; i < num_words; i = i + 1)
      axi_write(i*4, {prog_bytes[i*4+3], prog_bytes[i*4+2],
                      prog_bytes[i*4+1], prog_bytes[i*4]});
    axi_write(num_words*4, EBREAK);
    $display("Program written to BRAM + ebreak", num_words*4);

    @(negedge clk) loading = 1'b0;


    cycles = 0;
    while (cpu.state !== HALT && cycles < TIMEOUT) begin
      @(posedge clk);
      cycles = cycles + 1;
    end
    @(negedge clk);

    if (cpu.state !== HALT)
      $display("timeout after %0d cycles (PC = 0x%05h)", cycles, cpu.pc);
    else
      $display("CPU halted after %0d cycles, PC = 0x%05h, error = %b",
               cycles, cpu.pc, cpu_error);

    $display("");
    $display(" reg  |   value    | ascii | expected   | result");
    for (i = 0; i < NR; i = i + 1) begin
      v = reg_val(i);
      $display(" x%-3d | 0x%08h | %c%c%c%c  | 0x%08h | %s",
               i, v, pc_char(v[31:24]), pc_char(v[23:16]), pc_char(v[15:8]), pc_char(v[7:0]),
               expected[i], (v === expected[i]) ? "PASS" : "FAIL");
      if (v !== expected[i]) fails = fails + 1;
    end
    $display("");

    if (cpu_error !== 1'b0) begin
      $display("FAIL: error flag is set");
      fails = fails + 1;
    end

    if (fails == 0) $display("ALL CHECKS PASSED");
    else  $display("%0d CHECK(S) FAILED", fails);
    $finish;
  end

endmodule