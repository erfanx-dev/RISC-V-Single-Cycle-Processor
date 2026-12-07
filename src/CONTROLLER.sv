module CONTROL
    import RISCV_CONFIG::*;
(
    input  decoded_instr_t decoded,
    output control_t       ctrl
);

    always_comb begin
        ctrl = '0;
        ctrl.alu_func = ADD;
        ctrl.wb_sel   = WB_ALU;

        case (decoded.opc)

            OP: begin
                case ({decoded.f7, decoded.f3})
                    10'b0000000_000: begin
                        ctrl.reg_write = 1'b1;
                        ctrl.alu_func  = ADD;
                    end
                    10'b0100000_000: begin
                        ctrl.reg_write = 1'b1;
                        ctrl.alu_func  = SUB;
                    end
                    10'b0000000_111: begin
                        ctrl.reg_write = 1'b1;
                        ctrl.alu_func  = AND;
                    end
                    10'b0000000_110: begin
                        ctrl.reg_write = 1'b1;
                        ctrl.alu_func  = OR;
                    end
                    10'b0000000_010: begin
                        ctrl.reg_write = 1'b1;
                        ctrl.alu_func  = SLT;
                    end
                    default: ;
                endcase
            end

            OP_IMM: begin
                ctrl.alu_src_b = 1'b1;
                case (decoded.f3)
                    3'b000: begin
                        ctrl.reg_write = 1'b1;
                        ctrl.alu_func  = ADD;
                    end
                    3'b100: begin
                        ctrl.reg_write = 1'b1;
                        ctrl.alu_func  = XOR;
                    end
                    3'b110: begin
                        ctrl.reg_write = 1'b1;
                        ctrl.alu_func  = OR;
                    end
                    3'b010: begin
                        ctrl.reg_write = 1'b1;
                        ctrl.alu_func  = SLT;
                    end
                    default: ;
                endcase
            end

            LOAD: begin
                if (decoded.f3 == 3'b010) begin
                    ctrl.reg_write = 1'b1;
                    ctrl.alu_src_b = 1'b1;
                    ctrl.wb_sel    = WB_MEM;
                end
            end

            STORE: begin
                if (decoded.f3 == 3'b010) begin
                    ctrl.mem_write = 1'b1;
                    ctrl.alu_src_b = 1'b1;
                end
            end

            BRANCH: begin
                case (decoded.f3)
                    3'b000: begin
                        ctrl.branch   = 1'b1;
                        ctrl.alu_func = SUB;
                    end
                    3'b001: begin
                        ctrl.branch    = 1'b1;
                        ctrl.branch_ne = 1'b1;
                        ctrl.alu_func  = SUB;
                    end
                    default: ;
                endcase
            end

            JAL: begin
                ctrl.reg_write = 1'b1;
                ctrl.jump      = 1'b1;
                ctrl.wb_sel    = WB_PC4;
            end

            JALR: begin
                if (decoded.f3 == 3'b000) begin
                    ctrl.reg_write = 1'b1;
                    ctrl.alu_src_b = 1'b1;
                    ctrl.jump      = 1'b1;
                    ctrl.jalr      = 1'b1;
                    ctrl.wb_sel    = WB_PC4;
                end
            end

            LUI: begin
                ctrl.reg_write = 1'b1;
                ctrl.wb_sel    = WB_IMM;
            end

            default: ;

        endcase
    end

endmodule