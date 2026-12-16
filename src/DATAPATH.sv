module DATAPATH
    import RISCV_CONFIG::*;
(
    input  logic           clk,
    input  logic           rst,

    input  control_t       ctrl,

    output decoded_instr_t decoded,
    output logic           Zero_flag,
    output pc_t            PC
);

    pc_t Next_PC;
    pc_t PC_Plus4;
    pc_t PC_PlusImm;
    pc_t PC_Branch;
    pc_t PC_JALR;

    instr_t Raw_Instruction;
    instruction_t Instruction;

    data_t Read_Data1;
    data_t Read_Data2;

    data_t ALU_B;
    data_t Alu_result;

    data_t Memory_Data;
    data_t Write_Back;

    data_t WB_0;
    data_t WB_1;

    logic  Sel_WB_Mem;
    logic  Sel_WB_PC4;
    logic  Sel_WB_Imm;

    logic Branch_Taken;
    logic Take_Target;


    COUNTER #(.WIDTH(PC_WIDTH)) Program_Counter (
        .clk(clk),
        .rst(rst),
        .enable(1'b1),
        .ld_cnt(1'b1),
        .load_value(Next_PC),
        .count(PC)
    );


    ADDER #(.WIDTH(PC_WIDTH)) PC_Adder (
        .A(PC),
        .B(32'd4),
        .Sum(PC_Plus4)
    );


    INSTMEM #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .INST_WIDTH(INSTRUCTION_WIDTH),
        .DEPTH(INSTMEM_DEPTH)
    ) Instruction_Memory (
        .clk(clk),
        .rst(rst),
        .adr(PC),
        .inst(Raw_Instruction)
    );


    assign Instruction.raw = Raw_Instruction;


    INSTDEC Instruction_Decoder (
        .inst(Instruction),
        .decoded(decoded)
    );


    RF #(
        .WORD_WIDTH(XLEN),
        .NUMBER_OF_REGISTERS(REGFILE_DEPTH)
    ) Register_File (
        .clk(clk),
        .rst(rst),

        .write_enable(ctrl.reg_write),
        .write_data(Write_Back),

        .read_addr_1(decoded.rs1),
        .read_addr_2(decoded.rs2),
        .write_addr(decoded.rd),

        .read_data_1(Read_Data1),
        .read_data_2(Read_Data2)
    );


    MUX #(.WIDTH(XLEN)) ALU_B_MUX (
        .A(Read_Data2),
        .B(decoded.imm),
        .Sel(ctrl.alu_src_b),
        .Y(ALU_B)
    );


    ALU ALU_Unit (
        .A_in(Read_Data1),
        .B_in(ALU_B),
        .alu_func(ctrl.alu_func),
        .Alu_result(Alu_result),
        .Zero_flag(Zero_flag)
    );


    DATAMEM #(
        .WORD_WIDTH(XLEN),
        .ADDR_WIDTH(ADDR_WIDTH),
        .DEPTH(DATAMEM_DEPTH)
    ) Data_Memory (
        .clk(clk),
        .rst(rst),

        .write_enable(ctrl.mem_write),
        .adr(Alu_result),

        .write_data(Read_Data2),
        .read_data(Memory_Data)
    );


    ADDER #(.WIDTH(PC_WIDTH)) Branch_Adder (
        .A(PC),
        .B(decoded.imm),
        .Sum(PC_PlusImm)
    );


    assign Branch_Taken =
        ctrl.branch & (Zero_flag ^ ctrl.branch_ne);

    assign Take_Target = Branch_Taken | ctrl.jump;

    assign PC_JALR = {Alu_result[PC_WIDTH-1:1], 1'b0};


    MUX #(.WIDTH(PC_WIDTH)) Branch_MUX (
        .A(PC_Plus4),
        .B(PC_PlusImm),
        .Sel(Take_Target),
        .Y(PC_Branch)
    );


    MUX #(.WIDTH(PC_WIDTH)) JALR_MUX (
        .A(PC_Branch),
        .B(PC_JALR),
        .Sel(ctrl.jalr),
        .Y(Next_PC)
    );


    assign Sel_WB_Mem = (ctrl.wb_sel == WB_MEM);
    assign Sel_WB_PC4 = (ctrl.wb_sel == WB_PC4);
    assign Sel_WB_Imm = (ctrl.wb_sel == WB_IMM);


    MUX #(.WIDTH(XLEN)) WB_MUX0 (
        .A(Alu_result),
        .B(Memory_Data),
        .Sel(Sel_WB_Mem),
        .Y(WB_0)
    );


    MUX #(.WIDTH(XLEN)) WB_MUX1 (
        .A(WB_0),
        .B(PC_Plus4),
        .Sel(Sel_WB_PC4),
        .Y(WB_1)
    );


    MUX #(.WIDTH(XLEN)) WB_MUX2 (
        .A(WB_1),
        .B(decoded.imm),
        .Sel(Sel_WB_Imm),
        .Y(Write_Back)
    );

endmodule
