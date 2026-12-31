`timescale 1ns / 1ps

module branch_tb();

localparam DW = 32;
localparam NR = 32;
localparam AW = 20;
localparam HALT = 4'd3;
localparam TIMEOUT = 500;
localparam EBREAK = 32'h00100073;
localparam BEQ = 3'h0;
localparam BLT = 3'h4;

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
    .m_axi_awaddr(), .m_axi_awprot(), .m_axi_awvalid(), .m_axi_awready(1'b0),
    .m_axi_wdata(), .m_axi_wstrb(), .m_axi_wvalid(), .m_axi_wready(1'b0),
    .m_axi_bresp(2'b00), .m_axi_bvalid(1'b0), .m_axi_bready()
);

axi_bram_ctrl_0 my_bram(
    .s_axi_aclk(clk),
    .s_axi_aresetn(~rst),
    .s_axi_araddr(cpu_araddr),
    .s_axi_arprot(cpu_arprot),
    .s_axi_arready(arready),
    .s_axi_arvalid(cpu_arvalid & ~loading),
    .s_axi_awaddr(_awaddr),
    .s_axi_awprot(0),
    .s_axi_awready(awready),
    .s_axi_awvalid(_awvalid),
    .s_axi_bready(_bready),
    .s_axi_bresp(bresp),
    .s_axi_bvalid(bvalid),
    .s_axi_rdata(rdata),
    .s_axi_rready(cpu_rready),
    .s_axi_rresp(rresp),
    .s_axi_rvalid(rvalid),
    .s_axi_wdata(_wdata),
    .s_axi_wready(wready),
    .s_axi_wstrb('b1111),
    .s_axi_wvalid(_wvalid)
);

integer cycles;
integer fails;

function [31:0] addi(input [4:0] rd, input [4:0] rs1, input [11:0] imm);
    addi = {imm, rs1, 3'b000, rd, 7'b0010011};
endfunction

function [31:0] branch(input [2:0] funct3, input [4:0] rs1, input [4:0] rs2, input [12:0] imm);
    branch = {imm[12], imm[10:5], rs2, rs1, funct3, imm[4:1], imm[11], 7'b1100011};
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

    write_word('h000, addi(1, 0, 5));
    write_word('h004, addi(2, 0, 5));
    write_word('h008, addi(3, 0, -1));
    write_word('h00C, addi(4, 0, 7));

    write_word('h010, branch(BEQ, 1, 2, 8));
    write_word('h014, addi(10, 0, 1));

    write_word('h018, branch(BEQ, 1, 4, 8));
    write_word('h01C, addi(11, 0, 1));

    write_word('h020, branch(BLT, 3, 1, 8));
    write_word('h024, addi(12, 0, 1));

    write_word('h028, branch(BLT, 4, 1, 8));
    write_word('h02C, addi(13, 0, 1));

    write_word('h030, branch(BEQ, 0, 0, 12));
    write_word('h034, addi(14, 0, 1));
    write_word('h038, branch(BEQ, 0, 0, 8));
    write_word('h03C, branch(BEQ, 0, 0, -8));
    write_word('h040, EBREAK);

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

    chk("beq taken (5 == 5)", 10, 32'd0);

    chk("beq not taken (5 != 7)", 11, 32'd1);

    chk("blt taken (-1 < 5)", 12, 32'd0);

    chk("blt not taken (7 >= 5)", 13, 32'd1);

    chk("beq backward", 14, 32'd1);

    chk("branch does not write rd", 8, 32'd0);

    if (fails == 0) $display("ALL TESTS PASSED");
    else            $display("%0d TESTS FAILED", fails);
    $finish;
end

endmodule
