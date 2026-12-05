# PE-only synthesis script for fast iteration on processing_element.
# Uses separate report/netlist/results outputs so full-chip artifacts stay intact.

if {![info exists REPORT_DIR]} {
    set REPORT_DIR reports_pe
}
if {![info exists NETLIST_DIR]} {
    set NETLIST_DIR netlist_pe
}
if {![info exists RESULT_FILE]} {
    set RESULT_FILE results_pe.txt
}
if {![info exists MAP_OUTPUT]} {
    set MAP_OUTPUT ${NETLIST_DIR}/processing_element.mapped.v
}
if {![info exists INPUT_DELAY]} {
    set INPUT_DELAY 0.100
}

file mkdir $REPORT_DIR
file mkdir $NETLIST_DIR
remove_design -all
define_design_lib FreePDK_45nm -path "FreePDK_45nm"
set_host_options -max_cores 16

set SYN  /cad/synopsys/syn/M-2016.12-SP2/libraries/syn/
set OPENCELL_45 ./lib/

set link_library [list NangateOpenCellLibrary.db dw_foundation.sldb]
set target_library [list NangateOpenCellLibrary.db]
set synthetic_library [list dw_foundation.sldb]
set dw_lib     $SYN
set sym_lib    $OPENCELL_45
set target_lib $OPENCELL_45
set search_path [list ./ ../rtl/ $dw_lib $target_lib $sym_lib ../params/]

set file_list [list \
    ./defines.sv \
    ../logical/processing_element.sv \
]
analyze -library FreePDK_45nm -format sverilog $file_list
elaborate ${DESIGN_TARGET} -architecture verilog -library FreePDK_45nm
link

set CLK "clk"
set RST "rst_n"
create_clock $CLK -period $CLK_PERIOD
set_wire_load_model -name 1K_hvratio_1_4
set_wire_load_mode top
set_max_fanout 4.0 [get_ports "*" -filter {@port_direction != out}]
set all_inputs_wo_rst_clk [remove_from_collection [remove_from_collection [all_inputs] [get_port $CLK]] [get_port $RST]]
set_input_delay -clock $CLK $INPUT_DELAY $all_inputs_wo_rst_clk
set_driving_cell -lib_cell "INV_X1" -pin "ZN" [get_ports "*" -filter {@port_direction == in}]
set_max_area $TARGET_AREA
remove_driving_cell $RST
set_drive 0 $RST
set_dont_touch_network $RST

set_optimize_registers true -design ${DESIGN_TARGET}
if {![info exists GATE_CLOCK]} {
    set GATE_CLOCK 1
}
if {$GATE_CLOCK} {
    set_clock_gating_style -positive_edge_logic {integrated} -control_point before
    compile_ultra -retime -gate_clock -timing_high_effort_script
} else {
    compile_ultra -retime -timing_high_effort_script
}

redirect "${REPORT_DIR}/design_report" { report_design }
check_design
redirect "${REPORT_DIR}/design_check" { check_design }
report_area
redirect "${REPORT_DIR}/area_report" { report_area }
report_area -hierarchy
redirect "${REPORT_DIR}/area_report_hier" { report_area -hierarchy }
report_power
redirect "${REPORT_DIR}/power_report" { report_power -analysis_effort hi }
report_timing
redirect "${REPORT_DIR}/timing_report_maxsm" { report_timing -significant_digits 4 }
report_qor
redirect "${REPORT_DIR}/qor_report" { report_qor }
if {$GATE_CLOCK} {
    redirect "${REPORT_DIR}/clock_gating_report" { report_clock_gating -ungated }
}
check_error
redirect "${REPORT_DIR}/error_checking_report" { check_error }

write -format verilog -hierarchy -output $MAP_OUTPUT

# Overwrite previous PE results so sweeps do not append stale/bad runs.
sh rm -f $RESULT_FILE
echo $CLK_PERIOD >> $RESULT_FILE
sh cat ${REPORT_DIR}/error_checking_report >> $RESULT_FILE
sh grep -i slack ${REPORT_DIR}/timing_report_maxsm >> $RESULT_FILE
sh cat ${REPORT_DIR}/power_report | grep Total >> $RESULT_FILE
sh cat ${REPORT_DIR}/power_report | grep Cell | grep Leakage >> $RESULT_FILE
sh cat ${REPORT_DIR}/area_report | grep Total | grep cell >> $RESULT_FILE

exit
