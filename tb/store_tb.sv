`timescale 1ns / 1ps

module store_tb();

localparam DW = 32;
localparam NR = 32;
localparam AW = 20;
localparam HALT = 4'd3;
localparam TIMEOUT = 500;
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

integer cycles;
integer fails;

function [31:0] lui(input [4:0] rd, input [19:0] imm);
    lui = {imm, rd, 7'b0110111};
endfunction

function [31:0] addi(input [4:0] rd, input [4:0] rs1, input [11:0] imm);
    addi = {imm, rs1, 3'b000, rd, 7'b0010011};
endfunction

function [31:0] lw(input [4:0] rd, input [4:0] rs1, input [11:0] imm);
    lw = {imm, rs1, 3'b010, rd, 7'b0000011};
endfunction

function [31:0] store(input [2:0] funct3, input [4:0] rs2, input [4:0] rs1, input [11:0] imm);
    store = {imm[11:5], rs2, rs1, funct3, imm[4:0], 7'b0100011};
endfunction

task write_word(input [AW-1:0] addr, input [31:0] data);
    awvalid = 1;
    wvalid = 1;
    awaddr = addr;
    wdata = data;
    #20ns;
    awvalid = 0;
    wvalid = 0;
    bready = 1;
    #20ns;
    bready = 0;
    #20ns;
endtask

task chk(input string name, input integer idx, input [31:0] exp);
    if (registers[idx*DW +: DW] === exp) $display("PASS: %s", name);
    else begin
        $display("FAIL: %s - x%0d = 0x%08h, expected 0x%08h", name, idx, registers[idx*DW +: DW], exp);
        fails = fails + 1;
    end
endtask

initial begin
    fails = 0;
    loading = 1;

    rst = 1;
    #20ns;
    rst = 0;
    #60ns;

    write_word('h000, lui(1, 'hDEADC));
    write_word('h004, addi(1, 1, -273));
    write_word('h008, addi(2, 0, 'h400));
    write_word('h00C, store(3'h2, 1, 2, 0));
    write_word('h010, store(3'h0, 1, 2, 9));
    write_word('h014, store(3'h1, 1, 2, 14));
    write_word('h018, addi(4, 2, 'h20));
    write_word('h01C, store(3'h2, 1, 4, -4));
    write_word('h020, lw(3, 2, 0));
    write_word('h024, lw(5, 2, 8));
    write_word('h028, lw(6, 2, 12));
    write_word('h02C, lw(7, 2, 'h1C));
    write_word('h030, EBREAK);

    write_word('h400, 32'h00000000);
    write_word('h408, 32'h11223344);
    write_word('h40C, 32'h55667788);
    write_word('h41C, 32'h00000000);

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

    // sw writes the full word to 0x400
    chk("sw x1, 0(x2)", 3, 32'hDEADBEEF);

    // sb writes only byte 1 of the word at 0x408
    chk("sb x1, 9(x2)", 5, 32'h1122EF44);

    // sh writes only the upper half of the word at 0x40C
    chk("sh x1, 14(x2)", 6, 32'hBEEF7788);

    // sw with a negative offset writes to 0x41C
    chk("sw x1, -4(x4)", 7, 32'hDEADBEEF);

    if (fails == 0) $display("ALL TESTS PASSED");
    else $display("%0d TESTS FAILED", fails);
    $finish;
end

endmodule
