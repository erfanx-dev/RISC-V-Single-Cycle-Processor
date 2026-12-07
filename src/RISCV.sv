module RISCV
    import RISCV_CONFIG::*;
(
    input logic clk,
    input logic rst
);

    control_t       ctrl;
    decoded_instr_t decoded;
    logic           Zero_flag;
    pc_t            PC;

    DATAPATH Datapath (
        .clk(clk),
        .rst(rst),
        .ctrl(ctrl),
        .decoded(decoded),
        .Zero_flag(Zero_flag),
        .PC(PC)
    );

    CONTROL Control_Unit (
        .decoded(decoded),
        .ctrl(ctrl)
    );

endmodule