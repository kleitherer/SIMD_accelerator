.PHONY: int8_test int16_test int32_test instruction_test test debug clean

# Default Variables
TB_NAME:=top
TIMEOUT:=10000000
VERILOG_DIR=pe_lab
OUTPUT_FILE=result.bits

# Compiler Defines
CC=ivd-cc
MG=ivd-mg
AS=ivd-as
VG=ivd-gv
SIM=ivd-sim
PE_COUNT=64
SW_DIR=software

# VCS Compile Options
VCS = vcs
VCS_FLAGS= -sverilog -full64 -timescale=1ns/1ps -debug
VCS_GEN_FILES=simv simv.daidir DVEfiles csrc ucli.key vcdplus.vpd

# Directories/Files
SOFTWARE_DIR=software
MATRIX=matrix.npy
VECTOR=vector.npy
INSTRUCTIONS=inst.bits
ASM_FILE=mat_mul.asm
MEM0_CONFIG=mem0.bits
MEM1_CONFIG=mem1.bits


int8_test:
	rm -f $(OUTPUT_FILE) out.bits

	@# Compiling Software
	mkdir -p $(SOFTWARE_DIR)
	cd $(SOFTWARE_DIR) && $(MG) 1024 1024 -5 5 --out $(MATRIX) --seed     0
	cd $(SOFTWARE_DIR) && $(MG) 1024    1 -5 5 --out $(VECTOR) --seed 12345
	cd $(SOFTWARE_DIR) && $(CC) --pe_count $(PE_COUNT) $(MATRIX) $(VECTOR) INT8 --out_mem0 $(MEM0_CONFIG) --out_mem1 $(MEM1_CONFIG) --out_asm $(ASM_FILE)
	cd $(SOFTWARE_DIR) && $(AS) $(ASM_FILE) --out $(INSTRUCTIONS)

	@# Compiling Hardware
	$(VG) --pe_count $(PE_COUNT) --out ./testbench/defines.sv
	sed 's/VERILOG_DIR/$(VERILOG_DIR)/g' ./testbench/tb_top.f > ./testbench/tb_top_tmp.f
	$(VCS) $(VCS_FLAGS) -f ./testbench/tb_top_tmp.f -top tb_top
	rm ./testbench/tb_top_tmp.f

	@# Running Software Sim
	$(SIM) --pe_count $(PE_COUNT) --instruction_bits ./$(SOFTWARE_DIR)/$(INSTRUCTIONS) --mem0_bits ./$(SOFTWARE_DIR)/$(MEM0_CONFIG) --mem1_bits ./$(SOFTWARE_DIR)/$(MEM1_CONFIG)

	@# Running Hardware Sim
	export num_insts=$$( echo $$(( $$(wc -l < ./software/mat_mul.asm) + 1 )) ); \
	./simv +INST_COUNT=$$num_insts +INST_FILE=./$(SOFTWARE_DIR)/$(INSTRUCTIONS) +MEM0_FILE=./$(SOFTWARE_DIR)/$(MEM0_CONFIG) +MEM1_FILE=./$(SOFTWARE_DIR)/$(MEM1_CONFIG) +TIMEOUT=$(TIMEOUT) +OUTPUT_FILE=$(OUTPUT_FILE)

	@# 64-PE MEM2 dumps are larger (~134MB); wait until both files exist before diffing
	@for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do \
		if [ -s result.bits ] && [ -s out.bits ]; then break; fi; \
		sleep 2; \
	done
	@# Checking if the test passed
	./check_results.sh result.bits out.bits

int16_test:
	rm -f $(OUTPUT_FILE) out.bits

	@# Compiling Software
	mkdir -p $(SOFTWARE_DIR)
	cd $(SOFTWARE_DIR) && $(MG) 512 512 -5 5 --out $(MATRIX) --seed     0
	cd $(SOFTWARE_DIR) && $(MG) 512   1 -5 5 --out $(VECTOR) --seed 12345
	cd $(SOFTWARE_DIR) && $(CC) --pe_count $(PE_COUNT) $(MATRIX) $(VECTOR) INT16 --out_mem0 $(MEM0_CONFIG) --out_mem1 $(MEM1_CONFIG) --out_asm $(ASM_FILE)
	cd $(SOFTWARE_DIR) && $(AS) $(ASM_FILE) --out $(INSTRUCTIONS)

	@# Compiling Hardware
	$(VG) --pe_count $(PE_COUNT) --out ./testbench/defines.sv
	sed 's/VERILOG_DIR/$(VERILOG_DIR)/g' ./testbench/tb_top.f > ./testbench/tb_top_tmp.f
	$(VCS) $(VCS_FLAGS) -f ./testbench/tb_top_tmp.f -top tb_top
	rm ./testbench/tb_top_tmp.f

	@# Running Software Sim
	$(SIM) --pe_count $(PE_COUNT) --instruction_bits ./$(SOFTWARE_DIR)/$(INSTRUCTIONS) --mem0_bits ./$(SOFTWARE_DIR)/$(MEM0_CONFIG) --mem1_bits ./$(SOFTWARE_DIR)/$(MEM1_CONFIG)

	@# Running Hardware Sim
	export num_insts=$$( echo $$(( $$(wc -l < ./software/mat_mul.asm) + 1 )) ); \
	./simv +INST_COUNT=$$num_insts +INST_FILE=./$(SOFTWARE_DIR)/$(INSTRUCTIONS) +MEM0_FILE=./$(SOFTWARE_DIR)/$(MEM0_CONFIG) +MEM1_FILE=./$(SOFTWARE_DIR)/$(MEM1_CONFIG) +TIMEOUT=$(TIMEOUT) +OUTPUT_FILE=$(OUTPUT_FILE)

	@# 64-PE MEM2 dumps are larger (~134MB); wait until both files exist before diffing
	@for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do \
		if [ -s result.bits ] && [ -s out.bits ]; then break; fi; \
		sleep 2; \
	done
	@# Checking if the test passed
	./check_results.sh result.bits out.bits

int32_test:
	rm -f $(OUTPUT_FILE) out.bits

	@# Compiling Software
	mkdir -p $(SOFTWARE_DIR)
	cd $(SOFTWARE_DIR) && $(MG) 256 256 -5 5 --out $(MATRIX) --seed     0
	cd $(SOFTWARE_DIR) && $(MG) 256   1 -5 5 --out $(VECTOR) --seed 12345
	cd $(SOFTWARE_DIR) && $(CC) --pe_count $(PE_COUNT) $(MATRIX) $(VECTOR) INT32 --out_mem0 $(MEM0_CONFIG) --out_mem1 $(MEM1_CONFIG) --out_asm $(ASM_FILE)
	cd $(SOFTWARE_DIR) && $(AS) $(ASM_FILE) --out $(INSTRUCTIONS)

	@# Compiling Hardware
	$(VG) --pe_count $(PE_COUNT) --out ./testbench/defines.sv
	sed 's/VERILOG_DIR/$(VERILOG_DIR)/g' ./testbench/tb_top.f > ./testbench/tb_top_tmp.f
	$(VCS) $(VCS_FLAGS) -f ./testbench/tb_top_tmp.f -top tb_top
	rm ./testbench/tb_top_tmp.f

	@# Running Software Sim
	$(SIM) --pe_count $(PE_COUNT) --instruction_bits ./$(SOFTWARE_DIR)/$(INSTRUCTIONS) --mem0_bits ./$(SOFTWARE_DIR)/$(MEM0_CONFIG) --mem1_bits ./$(SOFTWARE_DIR)/$(MEM1_CONFIG)

	@# Running Hardware Sim
	export num_insts=$$( echo $$(( $$(wc -l < ./software/mat_mul.asm) + 1 )) ); \
	./simv +INST_COUNT=$$num_insts +INST_FILE=./$(SOFTWARE_DIR)/$(INSTRUCTIONS) +MEM0_FILE=./$(SOFTWARE_DIR)/$(MEM0_CONFIG) +MEM1_FILE=./$(SOFTWARE_DIR)/$(MEM1_CONFIG) +TIMEOUT=$(TIMEOUT) +OUTPUT_FILE=$(OUTPUT_FILE)

	@# 64-PE MEM2 dumps are larger (~134MB); wait until both files exist before diffing
	@for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do \
		if [ -s result.bits ] && [ -s out.bits ]; then break; fi; \
		sleep 2; \
	done
	@# Checking if the test passed
	./check_results.sh result.bits out.bits

instruction_test:
	$(VG) --pe_count $(PE_COUNT) --out ./testbench/defines.sv
	sed 's/VERILOG_DIR/$(VERILOG_DIR)/g' ./testbench/tb_top.f > ./testbench/tb_top_tmp.f
	$(VCS) $(VCS_FLAGS) -f ./testbench/tb_top_tmp.f -top tb_top
	rm ./testbench/tb_top_tmp.f
	rm -rf $(SOFTWARE_DIR)/instructions
	python3 generate_instruction_tests.py $(SOFTWARE_DIR)/instructions --pe_count $$(awk '$$2 == "PE_COUNT" {print $$3}' ./testbench/defines.sv)
	@status=0; for directory in $(SOFTWARE_DIR)/instructions/*; do \
		echo "Running $$directory"; \
		rm -f $$directory/out.bits $$directory/result.bits; \
		if $(AS) $$directory/program.asm --out $$directory/inst.bits && \
		   $(SIM) --pe_count $$(awk '$$2 == "PE_COUNT" {print $$3}' ./testbench/defines.sv) --instruction_bits $$directory/inst.bits --mem0_bits $$directory/mem0.bits --mem1_bits $$directory/mem1.bits --out $$directory/out.bits; then \
			num_insts=$$(( $$(wc -l < $$directory/program.asm) + 1 )); \
			if timeout 60 ./simv +INST_COUNT=$$num_insts +INST_FILE=$$directory/inst.bits +MEM0_FILE=$$directory/mem0.bits +MEM1_FILE=$$directory/mem1.bits +TIMEOUT=$(TIMEOUT) +OUTPUT_FILE=$$directory/result.bits; then \
				./check_results.sh $$directory/result.bits $$directory/out.bits || status=1; \
			else status=1; fi; \
		else status=1; fi; \
	done; exit $$status

test:
	@status=0; for target in instruction_test int8_test int16_test int32_test; do \
		$(MAKE) $$target || status=1; \
	done; exit $$status

debug:
	dve -vpd vcdplus.vpd -full64

clean:
	rm -rf $(VCS_GEN_FILES)
	rm -rf $(SW_DIR)
	rm -f  ./testbench/defines.sv
	rm -f  ./*.bits
