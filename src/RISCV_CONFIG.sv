package RISCV_CONFIG;

    parameter int XLEN                   = 32;
    parameter int INSTRUCTION_WIDTH      = 32;
    parameter int ADDR_WIDTH             = XLEN;
    parameter int PC_WIDTH               = XLEN;

    parameter int DATAMEM_DEPTH          = 8192;
    parameter int INSTMEM_DEPTH          = 8192;

    parameter int REGFILE_DEPTH          = 32;
    parameter int REGISTER_ADDRESS_WIDTH = $clog2(REGFILE_DEPTH);

    parameter int SHAMT_WIDTH            = $clog2(XLEN);
    parameter int OPCODE_WIDTH           = 7;
    localparam int ALUFUNC_WIDTH          = 3;
    parameter int FUNCT3_WIDTH           = 3;
    parameter int FUNCT7_WIDTH           = 7;
    parameter int BYTE_WIDTH             = 8;

    typedef logic signed [XLEN-1:0]                   data_t;
    typedef logic        [ADDR_WIDTH-1:0]             addr_t;
    typedef logic        [PC_WIDTH-1:0]               pc_t;
    typedef logic        [INSTRUCTION_WIDTH-1:0]      instr_t;
    typedef logic        [REGISTER_ADDRESS_WIDTH-1:0] reg_addr_t;
    typedef logic        [OPCODE_WIDTH-1:0]            opcode_t;
    typedef logic        [FUNCT3_WIDTH-1:0]            func3_t;
    typedef logic        [FUNCT7_WIDTH-1:0]            func7_t;
    typedef logic        [SHAMT_WIDTH-1:0]             shamt_t;

    typedef enum logic [ALUFUNC_WIDTH-1:0] {
        ADD = 3'd0,
        SUB = 3'd1,
        AND = 3'd2,
        OR  = 3'd3,
        XOR = 3'd4,
        SLT = 3'd5
    } alufunc_t;

    typedef struct packed {
        func7_t    f7;
        reg_addr_t rs2;
        reg_addr_t rs1;
        func3_t    f3;
        reg_addr_t rd;
        opcode_t   opc;
    } rtype_t;

    typedef struct packed {
        logic [11:0] imm;
        reg_addr_t   rs1;
        func3_t      f3;
        reg_addr_t   rd;
        opcode_t     opc;
    } itype_t;

    typedef struct packed {
        logic [6:0] imm_11_5;
        reg_addr_t  rs2;
        reg_addr_t  rs1;
        func3_t     f3;
        logic [4:0] imm_4_0;
        opcode_t    opc;
    } stype_t;

    typedef struct packed {
        logic       imm_12;
        logic [5:0] imm_10_5;
        reg_addr_t  rs2;
        reg_addr_t  rs1;
        func3_t     f3;
        logic [3:0] imm_4_1;
        logic       imm_11;
        opcode_t    opc;
    } btype_t;

    typedef struct packed {
        logic [19:0] imm_31_12;
        reg_addr_t   rd;
        opcode_t     opc;
    } utype_t;

    typedef struct packed {
        logic       imm_20;
        logic [9:0] imm_10_1;
        logic       imm_11;
        logic [7:0] imm_19_12;
        reg_addr_t  rd;
        opcode_t    opc;
    } jtype_t;

    typedef enum opcode_t {
        OP       = 7'h33,
        OP_IMM   = 7'h13,
        LOAD     = 7'h03,
        STORE    = 7'h23,
        BRANCH   = 7'h63,
        LUI      = 7'h37,
        AUIPC    = 7'h17,
        JAL      = 7'h6F,
        JALR     = 7'h67,
        MISC_MEM = 7'h0F,
        SYSTEM   = 7'h73
    } opcode_enum_t;

    typedef enum logic [2:0] {
        R_TYPE,
        I_TYPE,
        S_TYPE,
        B_TYPE,
        U_TYPE,
        J_TYPE,
        INVALID_TYPE
    } instr_format_t;

    typedef struct packed {
        logic [24:0] payload;
        opcode_t     opc;
    } common_instr_t;

    typedef union packed {
        instr_t        raw;
        common_instr_t common;

        rtype_t R;
        itype_t I;
        stype_t S;
        btype_t B;
        utype_t U;
        jtype_t J;
    } instruction_t;

    typedef struct packed {

        opcode_t        opc;

        reg_addr_t      rs1;
        reg_addr_t      rs2;
        reg_addr_t      rd;

        func3_t         f3;
        func7_t         f7;

        data_t          imm;
        shamt_t         shamt;

        instr_format_t  format;

    } decoded_instr_t;

    typedef enum logic [1:0] {
        WB_ALU = 2'b00,
        WB_MEM = 2'b01,
        WB_PC4 = 2'b10,
        WB_IMM = 2'b11
    } wb_sel_t;

    typedef struct packed {

        logic       reg_write;
        logic       mem_write;

        logic       alu_src_b;
        alufunc_t   alu_func;

        logic       branch;
        logic       branch_ne;

        logic       jump;
        logic       jalr;

        wb_sel_t    wb_sel;

    } control_t;

endpackage