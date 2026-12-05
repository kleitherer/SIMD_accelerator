# Fast top-level synthesis for quick area/power/timing reports.
# Lower optimization effort than dc_synth.tcl to reduce turnaround time.

file mkdir reports_fast
file mkdir netlist_fast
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
    ../logical/buffer.sv \
    ../logical/controller.sv \
    ../logical/instruction_memory.sv \
    ../logical/processing_element.sv \
    ../logical/top.sv \
    ./macros/array.sv \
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
set_input_delay -clock $CLK [expr $CLK_PERIOD*3/4] $all_inputs_wo_rst_clk
set_driving_cell -lib_cell "INV_X1" -pin "ZN" [get_ports "*" -filter {@port_direction == in}]
set_input_delay -clock $CLK 0 instruction_count
set_max_area $TARGET_AREA
remove_driving_cell $RST
set_drive 0 $RST
set_dont_touch_network $RST

# Fast compile path: no retime / no high-effort script.
# Note: compile_ultra does NOT accept -map_effort (that is a compile option).
compile_ultra -no_autoungroup

redirect "reports_fast/design_report" { report_design }
check_design
redirect "reports_fast/design_check" { check_design }
report_area
redirect "reports_fast/area_report" { report_area }
report_area -hierarchy
redirect "reports_fast/area_report_hier" { report_area -hierarchy }
report_power
redirect "reports_fast/power_report" { report_power -analysis_effort medium }
report_timing
redirect "reports_fast/timing_report_maxsm" { report_timing -significant_digits 4 }
report_qor
redirect "reports_fast/qor_report" { report_qor }
check_error
redirect "reports_fast/error_checking_report" { check_error }

write -format verilog -hierarchy -output "netlist_fast/top.mapped.v"

# Overwrite previous fast results so a failed/partial run cannot linger.
sh rm -f results_fast.txt
echo $CLK_PERIOD >> results_fast.txt
sh cat reports_fast/error_checking_report >> results_fast.txt
sh grep -i slack reports_fast/timing_report_maxsm >> results_fast.txt
sh cat reports_fast/power_report | grep Total >> results_fast.txt
sh cat reports_fast/power_report | grep Cell | grep Leakage >> results_fast.txt
sh cat reports_fast/area_report | grep Total | grep cell >> results_fast.txt

exit
