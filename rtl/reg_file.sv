`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 10/02/2026 07:11:32 PM
// Design Name: 
// Module Name: register_file
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module reg_file #(
 parameter DATA_WIDTH = 32,
 parameter NUM_REGS = 32,
 parameter ADDR_WIDTH = $clog2(NUM_REGS)
)(
 input  wire clk,
 input  wire rst,

 input  wire write_en,
 input  wire [ADDR_WIDTH-1:0] write_addr,
 input  wire [DATA_WIDTH-1:0] write_data,
 input  wire [ADDR_WIDTH-1:0] read_addr1,
 output wire [DATA_WIDTH-1:0] read_data1,
 input  wire [ADDR_WIDTH-1:0] read_addr2,
 output wire [DATA_WIDTH-1:0] read_data2,
 output wire [NUM_REGS*DATA_WIDTH-1:0] all_regs
);

 reg [DATA_WIDTH-1:0] regs [0:NUM_REGS-1];
 integer i;
 always @(posedge clk) begin
    if (rst) begin
       for (i = 0; i < NUM_REGS; i = i + 1)
          regs[i] <= {DATA_WIDTH{1'b0}};
    end else if (write_en && write_addr != 0 && write_addr < NUM_REGS) begin
       // ignoring writes to x0
       regs[write_addr] <= write_data;
    end
 end
 
 // read x0 as 0
 assign read_data1 = (read_addr1 == 0 || read_addr1 >= NUM_REGS) ? {DATA_WIDTH{1'b0}} : regs[read_addr1];
 assign read_data2 = (read_addr2 == 0 || read_addr2 >= NUM_REGS) ? {DATA_WIDTH{1'b0}} : regs[read_addr2];

genvar g;
 generate
    for (g = 0; g < NUM_REGS; g = g + 1) begin : flatten
        // assign the output 0 for the 0th register.
        if (g == 0) begin : zero
          assign all_regs[g*DATA_WIDTH +: DATA_WIDTH] = {DATA_WIDTH{1'b0}};
        end else begin : nz
          assign all_regs[g*DATA_WIDTH +: DATA_WIDTH] = regs[g];
      end
    end
 endgenerate
endmodule