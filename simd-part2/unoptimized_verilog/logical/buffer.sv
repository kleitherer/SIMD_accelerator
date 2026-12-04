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
    // decode instruction 
    // checking validity bc sometimes opcode field can hold leftover junk
    logic is_read, is_write;
    assign is_read  = buf_inst_valid && (buf_inst.opcode == `BUF_READ);
    assign is_write = buf_inst_valid && (buf_inst.opcode == `BUF_WRITE);

    // declares mema, memb signals (can have diff widths)
    logic [`BUF_MEMA_OFFSET_BITWIDTH-1:0] mema_d, mema_q;
    logic [`BUF_MEMB_OFFSET_BITWIDTH-1:0] memb_d, memb_q;
    logic [`BUF_MODE_BITWIDTH-1:0]        mode_d, mode_q;

    // read
    assign mema_d = is_read ? buf_inst.mema_offset : mema_q;
    assign memb_d = is_read ? buf_inst.memb_offset : memb_q;
    assign mode_d = is_read ? buf_inst.mode        : mode_q;

    logic                        write_q;
    logic [`MEM2_ADDR_WIDTH-1:0] write_addr_q;

    // writing 
    always_ff @(posedge clk or negedge rst_n) begin
        //reset
        if (!rst_n) begin
            mema_q       <= '0;
            memb_q       <= '0;
            mode_q       <= `MODE_INT32;
            write_q      <= 1'b0;
            write_addr_q <= '0;
        end else begin
            mema_q       <= mema_d;
            memb_q       <= memb_d;
            mode_q       <= mode_d;
            write_q      <= is_write;
            write_addr_q <= buf_inst.mema_offset;
        end
    end

    //
    logic [`MEM1_ADDR_WIDTH-1:0] vector_mem_addr;
    logic [`MEM1_BITWIDTH-1:0]   vector_mem_data;

    // translate instruction offset into mem1 address
    vector_decoder u_vector_addr_decoder (
        .data_from_mem('0),
        .addr_from_controller(memb_d),
        .addr_from_controller_reg('0),
        .mode(mode_d),
        .data_to_pe(),
        .addr_to_mem(vector_mem_addr)
    );

    // selecting which chunk of memory word will go to PE
    // runs 1 clock cycle after last instance (needs val to return)
    vector_decoder u_vector_data_decoder (
        .data_from_mem(vector_mem_data),
        .addr_from_controller('0),
        .addr_from_controller_reg(memb_q),
        .mode(mode_q),
        .data_to_pe(vector_data),
        .addr_to_mem()
    );

    // mem0 = matrix = read only
    // whole word goes to PE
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

    //mem1 = vector, read only
    // chunk of word goes to PE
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

    // mem2 = output, written when write_control_n is low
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
