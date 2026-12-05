`include "defines.sv"

module buffer (
    // Clock and Reset
    input wire clk,
    input wire rst_n,

    // Input Instruction
    input buf_inst_t    buf_inst,
    input logic         buf_inst_valid,

    // Outputs
    output logic [`MEM0_BITWIDTH-1:0] matrix_data,
    output logic [`MEM1_BITWIDTH-1:0] vector_data,
    input  logic [`MEM2_BITWIDTH-1:0] output_data
);

    // START IMPLEMENTATION
    // Your Code Here

    // here we're decoding the instruction

    // NOP, or buf_inst_valid low, makes both of these 0 and nothing happens.

    logic is_read, is_write;
    assign is_read  = buf_inst_valid && (buf_inst.opcode == `BUF_READ);
    assign is_write = buf_inst_valid && (buf_inst.opcode == `BUF_WRITE);

    // then we need to read the address (Q: is it going to mem0 or mem1, or which PE it's going to?)

    // The _q registers remember the last READ. The _d values are what the
    // memories get this cycle: the new READ if there is one, otherwise the
    // last one again, so the data going to the PEs stays the same.
    logic [`BUF_MEMA_OFFSET_BITWIDTH-1:0] mema_d, mema_q;
    logic [`BUF_MEMB_OFFSET_BITWIDTH-1:0] memb_d, memb_q;
    logic [`BUF_MODE_BITWIDTH-1:0]        mode_d, mode_q;

    assign mema_d = is_read ? buf_inst.mema_offset : mema_q;
    assign memb_d = is_read ? buf_inst.memb_offset : memb_q;
    assign mode_d = is_read ? buf_inst.mode        : mode_q;

    
    // WRITE must land after the PE pipeline has produced OUT data.
    // Same instruction timing:
    //   cycle B  : buffer sees WRITE (PE still sees previous instr)
    //   cycle B+1: PE sees OUT (controller's 1-cycle PE delay)
    //   cycle B+4: out_q is valid (3-stage PE: capture->s2->update)
    // So WRITE enable/addr need 4 cycles of delay from is_write.
    logic                        write_q;
    logic                        write_d1, write_d2, write_d3;
    logic [`MEM2_ADDR_WIDTH-1:0] write_addr_q;
    logic [`MEM2_ADDR_WIDTH-1:0] write_addr_d1, write_addr_d2, write_addr_d3;

    // Sequential: this is the only place state is stored (besides the memories).
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mema_q       <= '0;
            memb_q       <= '0;
            mode_q       <= `MODE_INT32;
            write_d1     <= 1'b0;
            write_d2     <= 1'b0;
            write_d3     <= 1'b0;
            write_q      <= 1'b0;
            write_addr_d1 <= '0;
            write_addr_d2 <= '0;
            write_addr_d3 <= '0;
            write_addr_q  <= '0;
        end else begin
            mema_q       <= mema_d;
            memb_q       <= memb_d;
            mode_q       <= mode_d;
            write_d1      <= is_write;
            write_d2      <= write_d1;
            write_d3      <= write_d2;
            write_q       <= write_d3;
            write_addr_d1 <= buf_inst.mema_offset;
            write_addr_d2 <= write_addr_d1;
            write_addr_d3 <= write_addr_d2;
            write_addr_q  <= write_addr_d3;
        end
    end

    // we use the vector decoder given

    // In INT8/INT16 mode one MEM1 word holds 4 or 2 vector elements. The
    // decoder turns memb_offset into a MEM1 address, then picks one element
    // out of the word and repeats it to fill 32 bits.
    logic [`MEM1_ADDR_WIDTH-1:0] vector_mem_addr;
    logic [`MEM1_BITWIDTH-1:0]   vector_mem_data;

    // This cycle: which MEM1 word to read.
    vector_decoder u_vector_addr_decoder (
        .data_from_mem('0),
        .addr_from_controller(memb_d),
        .addr_from_controller_reg('0),
        .mode(mode_d),
        .data_to_pe(),
        .addr_to_mem(vector_mem_addr)
    );

    // Next cycle, when the word comes out: which element of it to use. This
    // uses the registered offset and mode, because the data is one clock late.
    vector_decoder u_vector_data_decoder (
        .data_from_mem(vector_mem_data),
        .addr_from_controller('0),
        .addr_from_controller_reg(memb_q),
        .mode(mode_q),
        .data_to_pe(vector_data),
        .addr_to_mem()
    );

    // MEM0: matrix. Read only. The whole 512-bit word goes to the PEs.
    array #(
        .DW(`MEM0_BITWIDTH),
        .NW(`MEM0_DEPTH),
        .AW(`MEM0_ADDR_WIDTH)
    ) u_matrix_mem (
        .clk(clk),
        .cen('0),
        .wen('1),
        .gwen('1),
        .a(mema_d),
        .d('0),
        .q(matrix_data)
    );

    // MEM1: vector. Read only. Its word goes through the decoder above.
    array #(
        .DW(`MEM1_BITWIDTH),
        .NW(`MEM1_DEPTH),
        .AW(`MEM1_ADDR_WIDTH)
    ) u_vector_mem (
        .clk(clk),
        .cen('0),
        .wen('1),
        .gwen('1),
        .a(vector_mem_addr),
        .d('0),
        .q(vector_mem_data)
    );

    // MEM2: output. Written when write_control_n is 0 (it is active low).
    logic write_control_n;
    assign write_control_n = ~write_q;
    array #(
        .DW(`MEM2_BITWIDTH),
        .NW(`MEM2_DEPTH),
        .AW(`MEM2_ADDR_WIDTH),
        .INITIALIZE_MEMORY(1)
    ) u_output_mem (
        .clk(clk),
        .cen('0),
        .wen('0),
        .gwen(write_control_n),
        .a(write_addr_q),
        .d(output_data),
        .q()
    );


    // END IMPLEMENTATION


endmodule
