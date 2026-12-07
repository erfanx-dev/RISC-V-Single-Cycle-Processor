module RF #(
    parameter WORD_WIDTH = 32,
    parameter NUMBER_OF_REGISTERS = 32
) (
    input logic clk,
    input logic rst,
    input logic write_enable,
    input logic [WORD_WIDTH-1:0] write_data,
    input logic [$clog2(NUMBER_OF_REGISTERS)-1:0] read_addr_1,
    input logic [$clog2(NUMBER_OF_REGISTERS)-1:0] read_addr_2,
    input logic [$clog2(NUMBER_OF_REGISTERS)-1:0] write_addr,
    output logic [WORD_WIDTH-1:0] read_data_1,
    output logic [WORD_WIDTH-1:0] read_data_2
);

    logic signed [WORD_WIDTH-1:0] memory [0:NUMBER_OF_REGISTERS-1];

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            for (int i = 0; i < NUMBER_OF_REGISTERS; i++) begin
                memory[i] <= {WORD_WIDTH{1'b0}};
            end
        end
        else if (write_enable && (write_addr != '0)) begin
            memory[write_addr] <= write_data;
        end
    end

    assign read_data_1 = (read_addr_1 == '0) ? '0 : memory[read_addr_1];
    assign read_data_2 = (read_addr_2 == '0) ? '0 : memory[read_addr_2];

endmodule