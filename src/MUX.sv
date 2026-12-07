module MUX #(
    parameter WIDTH = 32,
    parameter SEL_WIDTH = 1
) (
    input logic [WIDTH-1:0] A,
    input logic [WIDTH-1:0] B,
    input logic [SEL_WIDTH-1:0] Sel,
    output logic [WIDTH-1:0] Y
);
    
    always_comb begin
        case (Sel)
            1'b0: Y = A;
            1'b1: Y = B;
            default: Y = {WIDTH{1'b0}};
        endcase
    end
endmodule
