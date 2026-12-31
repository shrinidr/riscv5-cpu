`timescale 1ns / 1ps

module cpu_bram_tb();

localparam DW = 32;
localparam NR = 32;
localparam AW = 20;
localparam HALT = 4'd3;
localparam TIMEOUT = 20000;
localparam EBREAK = 32'h00100073;

bit clk;
bit rst;
bit loading;

wire awready;
bit awvalid;
bit[AW-1:0] awaddr;
wire wready;
bit wvalid;
bit[31:0] wdata;
bit bready;
wire bvalid;
wire[1:0] bresp;

reg _awvalid;
reg[AW-1:0] _awaddr;
reg _wvalid;
reg[31:0] _wdata;
reg _bready;

wire[AW-1:0] cpu_araddr;
wire[2:0] cpu_arprot;
wire cpu_arvalid;
wire cpu_rready;
wire arready;
wire rvalid;
wire[31:0] rdata;
wire[1:0] rresp;

wire[AW-1:0] cpu_awaddr;
wire cpu_awvalid;
wire[31:0] cpu_wdata;
wire[3:0] cpu_wstrb;
wire cpu_wvalid;
wire cpu_bready;

wire cpu_error;
wire[NR*DW-1:0] registers;

always #5ns begin
    clk = ~clk;
end

always @ (posedge clk) begin
    _awvalid <= awvalid;
    _awaddr <= awaddr;
    _wvalid <= wvalid;
    _wdata <= wdata;
    _bready <= bready;
end

control_file #(.DATA_WIDTH(DW), .NUM_REGS(NR), .ADDR_WIDTH(AW)) cpu (
    .clk(clk), .rst(rst | loading),
    .error(cpu_error), .registers(registers),
    .m_axi_araddr(cpu_araddr), .m_axi_arprot(cpu_arprot),
    .m_axi_arvalid(cpu_arvalid), .m_axi_arready(arready),
    .m_axi_rdata(rdata), .m_axi_rresp(rresp),
    .m_axi_rvalid(rvalid), .m_axi_rready(cpu_rready),
    .m_axi_awaddr(cpu_awaddr), .m_axi_awprot(), .m_axi_awvalid(cpu_awvalid), .m_axi_awready(awready),
    .m_axi_wdata(cpu_wdata), .m_axi_wstrb(cpu_wstrb), .m_axi_wvalid(cpu_wvalid), .m_axi_wready(wready),
    .m_axi_bresp(bresp), .m_axi_bvalid(bvalid), .m_axi_bready(cpu_bready)
);

axi_bram_ctrl_0 my_bram(
    .s_axi_aclk(clk),
    .s_axi_aresetn(~rst),
    .s_axi_araddr(cpu_araddr),
    .s_axi_arprot(cpu_arprot),
    .s_axi_arready(arready),
    .s_axi_arvalid(cpu_arvalid & ~loading),
    .s_axi_awaddr(loading ? _awaddr : cpu_awaddr),
    .s_axi_awprot(0),
    .s_axi_awready(awready),
    .s_axi_awvalid(loading ? _awvalid : cpu_awvalid),
    .s_axi_bready(loading ? _bready : cpu_bready),
    .s_axi_bresp(bresp),
    .s_axi_bvalid(bvalid),
    .s_axi_rdata(rdata),
    .s_axi_rready(cpu_rready),
    .s_axi_rresp(rresp),
    .s_axi_rvalid(rvalid),
    .s_axi_wdata(loading ? _wdata : cpu_wdata),
    .s_axi_wready(wready),
    .s_axi_wstrb(loading ? 4'b1111 : cpu_wstrb),
    .s_axi_wvalid(loading ? _wvalid : cpu_wvalid)
);

reg [7:0] my_memory[511:0];
integer cycles;
integer fails;
integer end_addr;

initial begin
    fails = 0;
    loading = 1;
    for (int i = 0; i < 512; i++) my_memory[i] = 8'hxx;

    $readmemh("lab4_binary.hex", my_memory);

    end_addr = 0;
    while (end_addr < 512 && my_memory[end_addr] !== 8'hxx) end_addr += 4;
    if (end_addr == 0) begin
        $display("FAIL: could not read lab4_binary.hex");
        $finish;
    end
    if (end_addr < 512)
        {my_memory[end_addr+3], my_memory[end_addr+2], my_memory[end_addr+1], my_memory[end_addr]} = EBREAK;

    for (int i = 0; i < 512; i++)
        if (my_memory[i] === 8'hxx) my_memory[i] = 8'h00;

    rst = 1;
    #20ns;
    rst = 0;
    #20ns;

    #40ns;

    for (int i = 0; i < 512; i+=4) begin
        awvalid = 1;
        wvalid = 1;
        awaddr = i;
        wdata = {my_memory[i+3], my_memory[i+2], my_memory[i+1], my_memory[i]};
        #20ns;
        awvalid = 0;
        wvalid = 0;
        bready = 1;
        #20ns;
        bready = 0;
        #20ns;
    end

    #20ns;

    @(negedge clk);
    loading = 0;

    cycles = 0;
    while (cpu.state !== HALT && cycles < TIMEOUT) begin
        @(posedge clk);
        cycles = cycles + 1;
    end
    @(negedge clk);

    if (cpu.state !== HALT) begin
        $display("FAIL: timeout, pc = 0x%05h", cpu.pc);
        fails = fails + 1;
    end
    if (cpu_error !== 1'b0) begin
        $display("FAIL: error flag is set");
        fails = fails + 1;
    end

    for (int i = 0; i < NR; i++)
        $display("x%0d = 0x%08h", i, registers[i*DW +: DW]);

    if (fails == 0) $display("CPU HALTED WITH NO ERROR");
    else            $display("%0d CHECKS FAILED", fails);
    $finish;
end

endmodule
