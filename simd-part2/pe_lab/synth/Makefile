
# Tools
VG=ivd-gv

# Parameters to Run Synthesis With
CLK_PERIOD=1.500;   # Full-chip target clock (ns)
TARGET_AREA=150000; # Target Area (um^2)
DESIGN_TARGET=top;  # Design Name
PE_COUNT=32
PE_CLK_PERIOD=1.500;   # PE-only target period (ns)
PE_INPUT_DELAY=0.100;  # PE-only input delay (ns)
GATE_CLOCK=1

SET_SYNTH_PARAMS = 	\
			set DESIGN_TARGET  $(DESIGN_TARGET);  \
			set CLK_PERIOD     $(CLK_PERIOD); 	  \
			set TARGET_AREA    $(TARGET_AREA);	\
			set GATE_CLOCK     $(GATE_CLOCK);


DC_COMMAND_STRING = "$(SET_SYNTH_PARAMS) source -echo -verbose dc_synth.tcl"

SET_PE_SYNTH_PARAMS = \
			set DESIGN_TARGET processing_element; \
			set CLK_PERIOD $(PE_CLK_PERIOD); \
			set INPUT_DELAY $(PE_INPUT_DELAY); \
			set TARGET_AREA $(TARGET_AREA); \
			set GATE_CLOCK $(GATE_CLOCK); \
			set REPORT_DIR reports_pe; \
			set NETLIST_DIR netlist_pe; \
			set RESULT_FILE results_pe.txt; \
			set MAP_OUTPUT netlist_pe/processing_element.mapped.v;

DC_PE_COMMAND_STRING = "$(SET_PE_SYNTH_PARAMS) source -echo -verbose dc_synth_pe.tcl"
DC_FAST_COMMAND_STRING = "$(SET_SYNTH_PARAMS) source -echo -verbose dc_synth_fast.tcl"

synthesize:
	@# Generating defines.sv
	$(VG) --pe_count $(PE_COUNT) --out defines.sv
	dc_shell-t -64bit -x $(DC_COMMAND_STRING) 2>&1 | tee -i compile.log

synthesize_pe:
	@# Generating defines.sv for PE-only synthesis
	$(VG) --pe_count $(PE_COUNT) --out defines.sv
	dc_shell-t -64bit -x $(DC_PE_COMMAND_STRING) 2>&1 | tee -i compile_pe.log

synthesize_fast:
	@# Fast top-level synthesis for quick report turnaround
	$(VG) --pe_count $(PE_COUNT) --out defines.sv
	dc_shell-t -64bit -x $(DC_FAST_COMMAND_STRING) 2>&1 | tee -i compile_fast.log

clean:
	rm -f  *.log
	rm -rf reports
	rm -rf reports_pe
	rm -rf reports_fast
	rm -rf netlist
	rm -rf netlist_pe
	rm -rf netlist_fast
	rm -f  default.svf
	rm -f  results.txt
	rm -f  results_pe.txt
	rm -f  results_fast.txt
	rm -f  defines.sv
	rm -rf FreePDK_45nm
	rm -rf alib-52
	# Keep baseline snapshots (reports_pe_1 / compile_pe_1.log / results_pe_1.txt)
