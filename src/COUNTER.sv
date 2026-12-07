module COUNTER #(
    parameter WIDTH = 32
)(
    input  logic clk,
    input  logic rst,
    input  logic enable,
    input  logic ld_cnt,
    input  logic [WIDTH-1:0] load_value,
    output logic [WIDTH-1:0] count
);

    always_ff @(posedge clk or posedge rst) begin

        if (rst)
            count <= '0;

        else if (enable) begin

            if (ld_cnt)
                count <= load_value;

            else
                count <= count + 1'b1;

        end

    end

endmodule