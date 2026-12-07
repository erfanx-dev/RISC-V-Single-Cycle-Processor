module DATAMEM #(
    parameter WORD_WIDTH = 32,
    parameter ADDR_WIDTH = 32,
    parameter DEPTH = 8192
) (
    input  logic                  clk,
    input  logic                  rst,
    input  logic                  write_enable,
    input  logic [ADDR_WIDTH-1:0] adr,
    input  logic [WORD_WIDTH-1:0] write_data,
    output logic [WORD_WIDTH-1:0] read_data
);

    logic signed [WORD_WIDTH-1:0] memory [0:DEPTH-1];

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            $readmemh("data.mem", memory);
        end
        else if (write_enable) begin
            memory[adr[ADDR_WIDTH-1:2]] <= write_data;
        end
    end

    assign read_data = memory[adr[ADDR_WIDTH-1:2]];

endmodule