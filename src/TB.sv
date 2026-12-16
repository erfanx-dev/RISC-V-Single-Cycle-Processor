COMPILER = iverilog
SIMULATOR = vvp
FLAGS = -g2012 -Wall

SRCFILES = src/RISCV_CONFIG.sv \
           $(filter-out src/RISCV_CONFIG.sv,$(wildcard src/*.sv)) \
           Testbench.sv

OUTPUT = sim/RISCV.vvp
WAVE   = sim/RISCV.vcd
TOP = Testbench

.PHONY: all compile simulate wave clean assemble

all: compile

assemble:
	python3 assembler/assembly_to_machine.py assembler/sort.s inst.mem

compile: $(OUTPUT)

$(OUTPUT): $(SRCFILES) Makefile
	mkdir -p sim
	$(COMPILER) $(FLAGS) -s $(TOP) -o $@ $(SRCFILES)

simulate: compile inst.mem data.mem
	$(SIMULATOR) $(OUTPUT)

wave: simulate
	gtkwave $(WAVE) &

clean:
	rm -f $(OUTPUT) $(WAVE)
