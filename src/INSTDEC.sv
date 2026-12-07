module INSTDEC
    import RISCV_CONFIG::*;
(
    input  instruction_t   inst,
    output decoded_instr_t decoded
);

    always_comb begin

        decoded = '0;

        decoded.opc    = inst.common.opc;
        decoded.rs1    = inst.R.rs1;
        decoded.rs2    = inst.R.rs2;
        decoded.rd     = inst.R.rd;
        decoded.f3     = inst.R.f3;
        decoded.f7     = inst.R.f7;
        decoded.shamt  = inst.I.imm[SHAMT_WIDTH-1:0];
        decoded.format = INVALID_TYPE;

        case (decoded.opc)

            OP: begin
                decoded.format = R_TYPE;
            end

            OP_IMM, LOAD, JALR: begin
                decoded.format = I_TYPE;
                decoded.imm = $signed(inst.I.imm);
            end

            STORE: begin
                decoded.format = S_TYPE;

                decoded.imm = $signed({
                    inst.S.imm_11_5,
                    inst.S.imm_4_0
                });
            end

            BRANCH: begin
                decoded.format = B_TYPE;

                decoded.imm = $signed({
                    inst.B.imm_12,
                    inst.B.imm_11,
                    inst.B.imm_10_5,
                    inst.B.imm_4_1,
                    1'b0
                });
            end

            LUI, AUIPC: begin
                decoded.format = U_TYPE;

                decoded.imm = {
                    inst.U.imm_31_12,
                    12'b0
                };
            end

            JAL: begin
                decoded.format = J_TYPE;

                decoded.imm = $signed({
                    inst.J.imm_20,
                    inst.J.imm_19_12,
                    inst.J.imm_11,
                    inst.J.imm_10_1,
                    1'b0
                });
            end

            MISC_MEM, SYSTEM: begin
                decoded.format = I_TYPE;
            end

            default: begin
                decoded.format = INVALID_TYPE;
            end

        endcase

    end

endmodule