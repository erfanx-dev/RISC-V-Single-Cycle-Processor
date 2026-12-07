module INSTMEM # (
    parameter ADDR_WIDTH = 32,
    parameter INST_WIDTH = 32,
    parameter DEPTH = 8192
) (
    input logic clk,
    input logic rst,
    input logic [ADDR_WIDTH-1:0] adr,
    output logic [INST_WIDTH-1:0] inst
);

    logic signed [INST_WIDTH-1:0] memory [0:DEPTH-1];

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            $readmemh("inst.mem", memory);
        end
    end

    assign inst = memory[adr[ADDR_WIDTH-1:2]];
    
endmodule