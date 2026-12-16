`timescale 1ns/1ps

module Testbench;

    localparam int N = 20;
    localparam int MAX_CYCLES = 3000;
    localparam logic [31:0] HALT_PC = 32'h00000038;

    logic clk = 0;
    logic rst = 0;

    logic signed [31:0] original [0:N-1];
    logic signed [31:0] expected [0:N-1];
    logic signed [31:0] temp;
    integer cycles, errors, min_index;

    RISCV dut (.clk(clk), .rst(rst));

    always #5 clk = ~clk;

    // ---------------- Waveform dump (view with: make wave) ----------------
    initial begin
        $dumpfile("sim/RISCV.vcd");
        $dumpvars(0, Testbench);
    end

    // iverilog does not dump unpacked arrays, so the register file and the
    // sorted region of the data memory are probed word by word.
    // In GTKWave: Testbench -> Reg[i].value and Mem[i].value
    genvar k;
    generate
        for (k = 0; k < 32; k++) begin : Reg
            wire signed [31:0] value = dut.Datapath.Register_File.memory[k];
        end
        for (k = 0; k < N; k++) begin : Mem
            wire signed [31:0] value = dut.Datapath.Data_Memory.memory[k];
        end
    endgenerate

    initial begin
        $readmemh("data.mem", original);
        #1 rst = 1;
        repeat (2) @(negedge clk);

        for (int i = 0; i < N; i++) begin
            if ((^original[i] === 1'bx) ||
                (dut.Datapath.Data_Memory.memory[i] !== original[i]))
                $fatal(1, "FAIL: initial memory at index %0d", i);
            expected[i] = original[i];
        end

        // Independent reference: selection sort of signed 32-bit values.
        for (int i = 0; i < N-1; i++) begin
            min_index = i;
            for (int j = i+1; j < N; j++) begin
                if (expected[j] < expected[min_index])
                    min_index = j;
            end
            temp = expected[i];
            expected[i] = expected[min_index];
            expected[min_index] = temp;
        end

        rst = 0;
        cycles = 0;
        errors = 0;

        while ((dut.PC !== HALT_PC) && (cycles < MAX_CYCLES)) begin
            @(negedge clk);
            cycles = cycles + 1;
        end

        if (dut.PC !== HALT_PC)
            $fatal(1, "FAIL: timeout after %0d cycles, PC=%08h", cycles, dut.PC);

        // Confirm that the final JAL x0, end actually holds the PC.
        repeat (2) begin
            @(negedge clk);
            if (dut.PC !== HALT_PC)
                $fatal(1, "FAIL: final jump did not hold PC");
        end

        $display("\nIndex |       Before |        After |     Expected");
        for (int i = 0; i < N; i++) begin
            $display("%5d | %12d | %12d | %12d", i,
                     original[i],
                     $signed(dut.Datapath.Data_Memory.memory[i]),
                     expected[i]);
            if (dut.Datapath.Data_Memory.memory[i] !== expected[i])
                errors = errors + 1;
        end

        if (dut.Datapath.Register_File.memory[0] !== 32'b0)
            $fatal(1, "FAIL: x0 is not zero");

        $display("Cycles to end: %0d", cycles);
        if (errors == 0)
            $display("PASS: All 20 elements sorted correctly.");
        else
            $fatal(1, "FAIL: %0d incorrect elements", errors);

        $finish;
    end

endmodule
