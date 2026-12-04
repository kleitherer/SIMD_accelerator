`include "defines.sv"
// each pe sliced across matrix, output word
module top(

    // Clock and Reset Inputs
    input wire clk,
    input wire rst_n,

    // Controls How Many Instructions Will be Executed
    input logic [`IMEM_ADDR_WIDTH-1:0] instruction_count
);

    // Top Level Signals
    instruction_t inst;
    wire          inst_valid;
    wire          inst_exec_begins;

    instruction_memory u_instruction_memory (
        .clk(clk),
        .rst_n(rst_n),
        .inst(inst),
        .inst_valid(inst_valid),
        .advance_pointer(inst_exec_begins),
        .instruction_count(instruction_count)
    );

    // START IMPLEMENTATION
    // Your Code Here

    // top has no logic of its own. It places the controller, the buffer and
    // the PEs, and wires them together.

    // Instructions coming out of the controller
    pe_inst_t  pe_inst;
    wire       pe_inst_valid;
    buf_inst_t buf_inst;
    wire       buf_inst_valid;

    // Data between the buffer and the PEs
    wire [`MEM0_BITWIDTH-1:0] matrix_data;   // 512 bits: one 32-bit slice per PE
    wire [`MEM1_BITWIDTH-1:0] vector_data;   // 32 bits: every PE gets the same value
    wire [`MEM2_BITWIDTH-1:0] output_data;   // 512 bits: the 16 PE outputs side by side

    // Controller: takes one instruction at a time from the instruction memory
    // and sends a buffer instruction and a PE instruction each cycle.
    controller u_controller (
        .clk(clk),
        .rst_n(rst_n),
        .inst(inst),
        .inst_valid(inst_valid),
        .inst_exec_begins(inst_exec_begins),
        .pe_inst(pe_inst),
        .pe_inst_valid(pe_inst_valid),
        .buf_inst(buf_inst),
        .buf_inst_valid(buf_inst_valid)
    );

    // Buffer: the three memories. It reads matrix and vector data out to the
    // PEs and stores the PE outputs on a WRITE.
    buffer u_buffer (
        .clk(clk),
        .rst_n(rst_n),
        .buf_inst(buf_inst),
        .buf_inst_valid(buf_inst_valid),
        .matrix_data(matrix_data),
        .vector_data(vector_data),
        .output_data(output_data)
    );

    // The PEs. All of them get the same instruction and the same vector value.
    // PE i gets its own 32-bit slice of the matrix word, and its output goes
    // into the same slice position of the output word.

    // one matrix word is a small window (few cols and rows)
    // we write into output word instead of output matrix for flexibility to work w matrix of any size
    genvar i;
    generate
        for (i = 0; i < `PE_COUNT; i++) begin : g_pe
            processing_element u_processing_element (
                .clk(clk),
                .rst_n(rst_n),
                .pe_inst(pe_inst),
                .pe_inst_valid(pe_inst_valid),
                .vector_input(vector_data),
                .matrix_input(matrix_data[i*`PE_INPUT_BITWIDTH +: `PE_INPUT_BITWIDTH]),
                .vector_output(output_data[i*`PE_OUTPUT_BITWIDTH +: `PE_OUTPUT_BITWIDTH])
            );
        end
    endgenerate

    // END IMPLEMENTATION


endmodule
