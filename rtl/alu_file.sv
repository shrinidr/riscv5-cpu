module alu_file #(
    parameter OPWIDTH = 1
)(
    input [OPWIDTH-1:0] op1,
    input [OPWIDTH-1:0] op2,
    input [3:0] control,
    output logic [OPWIDTH-1:0] res,
    output logic error);
        always_comb begin
        error = 1'b0;
        case (control)
            4'b0000:  res = ~op1;
            4'b0001:  res = op1 ^ op2;
            4'b0010:  res = op1 & op2;
            4'b0011:  res = op1 | op2;
            4'b0100:  res = ~(op1 ^ op2);
            // Inorder: logical (+arithmetic left), logical right, arithmetic right
            4'b0101:  res = op1 << op2;
            4'b0110:  res = op1 >> op2;
            4'b0111:  res = op1 <<< op2;
            4'b1000:  res = $signed(op1) >>> op2;
            4'b1001: {error, res} = {1'b0, op1} + {1'b0, op2};
            4'b1010: {error, res} = {1'b0, op1} - {1'b0, op2};
            4'b1011:  res = op1 < op2;
            4'b1100:  res = op1 > op2;
            4'b1101:  res = op1 == op2;
            4'b1110:  res = $signed(op1) < $signed(op2);
            
            default: begin
                res   = '0;
                error = 1'b1;
            end
        endcase
    end
endmodule
