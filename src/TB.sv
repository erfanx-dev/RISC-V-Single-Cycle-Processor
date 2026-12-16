
`timescale 1ns/1ps

module Testbench;

    logic clk = 0;
    logic rst = 0;

    integer i;
    integer cycles = 0;
    integer errors = 0;

    localparam integer MAX_CYCLES = 3000;
    localparam logic [31:0] HALT_PC = 32'h00000038;

    logic [31:0] expected [0:19];

    RISCV dut (
        .clk(clk),
        .rst(rst)
    );

    always #5 clk = ~clk;

    initial begin

        expected[0]  = 32'h80000000;
        expected[1]  = 32'hFFFFFFE2;
        expected[2]  = 32'hFFFFFFF4;
        expected[3]  = 32'hFFFFFFF9;
        expected[4]  = 32'hFFFFFFFC;
        expected[5]  = 32'hFFFFFFFF;
        expected[6]  = 32'hFFFFFF9C;
        expected[7]  = 32'h00000000;
        expected[8]  = 32'h00000002;
        expected[9]  = 32'h00000003;
        expected[10] = 32'h00000005;
        expected[11] = 32'h00000005;
        expected[12] = 32'h00000008;
        expected[13] = 32'h00000009;
        expected[14] = 32'h0000000F;
        expected[15] = 32'h00000011;
        expected[16] = 32'h00000019;
        expected[17] = 32'h0000002A;
        expected[18] = 32'h00000064;
        expected[19] = 32'h7FFFFFFF;

        $dumpfile("sim/riscv.vcd");
        $dumpvars(0, dut);

        #1 rst = 1;
        repeat (2) @(negedge clk);
        rst = 0;

        $display("Processor started...");

        while (dut.PC !== HALT_PC && cycles < MAX_CYCLES) begin
            @(negedge clk);
            cycles = cycles + 1;
        end

        if (dut.PC !== HALT_PC)
            $fatal(1, "FAIL: Processor timeout! PC = %h", dut.PC);

        for (i = 0; i < 20; i = i + 1) begin

            if (dut.Datapath.Data_Memory.memory[i] !== expected[i]) begin
                errors = errors + 1;

                $display("FAIL: Memory[%0d]", i);
                $display("Expected: %h", expected[i]);
                $display("Actual  : %h",
                    dut.Datapath.Data_Memory.memory[i]);
            end

        end

        $display("-----------------------------");
        $display("Cycles: %0d", cycles);
        $display("Errors: %0d", errors);

        if (errors == 0)
            $display("PASS: Bubble Sort successful!");
        else
            $display("FAIL: Sorting is incorrect!");

        $finish;

    end

endmodule
