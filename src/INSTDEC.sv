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
                decoded.imm = {{(XLEN-12){inst.raw[31]}}, inst.raw[31:20]};
            end

            STORE: begin
                decoded.format = S_TYPE;

                decoded.imm = {
                    {(XLEN-12){inst.raw[31]}},
                    inst.raw[31:25],
                    inst.raw[11:7]
                };
            end

            BRANCH: begin
                decoded.format = B_TYPE;

                decoded.imm = {
                    {(XLEN-13){inst.raw[31]}},
                    inst.raw[31],
                    inst.raw[7],
                    inst.raw[30:25],
                    inst.raw[11:8],
                    1'b0
                };
            end

            LUI, AUIPC: begin
                decoded.format = U_TYPE;

                decoded.imm = {
                    inst.raw[31:12],
                    12'b0
                };
            end

            JAL: begin
                decoded.format = J_TYPE;

                decoded.imm = {
                    {(XLEN-21){inst.raw[31]}},
                    inst.raw[31],
                    inst.raw[19:12],
                    inst.raw[20],
                    inst.raw[30:21],
                    1'b0
                };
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
