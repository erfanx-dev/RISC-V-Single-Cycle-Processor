module ALU
    import RISCV_CONFIG::*;
(
    input  data_t    A_in,
    input  data_t    B_in,
    input  alufunc_t alu_func,
    output data_t    Alu_result,
    output logic     Zero_flag
);

    always_comb begin

        case (alu_func)

            ADD: Alu_result = A_in + B_in;
            SUB: Alu_result = A_in - B_in;
            AND: Alu_result = A_in & B_in;
            OR:  Alu_result = A_in | B_in;
            XOR: Alu_result = A_in ^ B_in;
            SLT: Alu_result = $signed(A_in) < $signed(B_in);

            default: Alu_result = '0;

        endcase

        Zero_flag = (Alu_result == '0);

    end

endmodule