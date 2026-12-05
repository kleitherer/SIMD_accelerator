`include "defines.sv"

module controller(

    // Clock and Reset
    input wire clk,
    input wire rst_n,

    // Input Instruction
    input  instruction_t inst,
    input  logic         inst_valid,
    output logic         inst_exec_begins,

    // Output Instructions to PEs/Buffer
    output pe_inst_t     pe_inst,
    output logic         pe_inst_valid,
    output buf_inst_t    buf_inst,
    output logic         buf_inst_valid

);

    typedef enum {IDLE, EXECUTING} fsm_t; 
    fsm_t state;

    // START IMPLEMENTATION
    // the controller takes an instruction as input from an instruction memory (instruction_t inst)
    // its job is to decide what happens each cycle... 

    // inst_q is our working copy of the instruction we are executing right now.
    // We copy inst into it when we start an instruction. On each repeat we
    // step its two offsets and count its count field down to 0.
    instruction_t inst_q;

    // if pe_inst_valid is true... then we
    // memA and memB offset is repeated
    //   pe_inst_valid and buf_inst_valid are outputs, so this module sets them.
    //   They tell the PEs and the buffer that pe_inst / buf_inst are real this cycle.

    // IDLE with an instruction waiting: take it. This same signal tells the
    // instruction memory to move on to the next instruction.
    assign inst_exec_begins = (state == IDLE) && inst_valid;

    // The buffer gets its instruction first, straight from the working copy,
    // for every cycle we spend in EXECUTING.
    assign buf_inst       = inst_q.buf_instruction;
    assign buf_inst_valid = (state == EXECUTING);

     // Sequential: this is the only place state is stored
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= IDLE;
            inst_q        <= '0;
            pe_inst       <= '0;
            pe_inst_valid <= 1'b0;
        end else begin

            // send out pe_instruction
            // The PEs get it one clock after the buffer does, because the
            // memories give their data one clock after they get an address.
            pe_inst       <= inst_q.pe_instruction;
            pe_inst_valid <= (state == EXECUTING);

            case (state)
                IDLE: begin
                    if (inst_valid) begin
                        inst_q <= inst;
                        state  <= EXECUTING;
                    end
                end
                EXECUTING: begin
                    // count holds "repeats left", so the instruction runs Count + 1 times
                    if (inst_q.count != '0) begin
                        // on each repeat, add mema_inc to mema_offset and memb_inc to memb_offset
                        inst_q.count                       <= inst_q.count - 1'b1;
                        inst_q.buf_instruction.mema_offset <= inst_q.buf_instruction.mema_offset + inst_q.mema_inc;
                        inst_q.buf_instruction.memb_offset <= inst_q.buf_instruction.memb_offset + inst_q.memb_inc;
                    end else begin
                        state <= IDLE;
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end


    // Your Code Here
    // END IMPLEMENTATION

endmodule

