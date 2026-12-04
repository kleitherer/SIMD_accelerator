`include "defines.sv"

// Signed 17x17 multiplier. Each PE instantiates four of these and reuses
// them for every mode. INT8 and INT16 sign-extend into them. INT32 uses
// all four as the partial products of one 32x32 multiply. The extra bit
// above 16 is a zero when that half is unsigned and a copy of the sign
// when that half is signed.
module shared_mul17 (
    input  logic signed [16:0] a,
    input  logic signed [16:0] b,
    output logic signed [33:0] p
);
    assign p = a * b;
endmodule

module processing_element(

    // Clock and Reset Inputs
    input wire clk,
    input wire rst_n,

    // Input Instruction
    input pe_inst_t     pe_inst,
    input logic         pe_inst_valid,

    // Input Operands
    input logic [`PE_INPUT_BITWIDTH-1:0] vector_input,
    input logic [`PE_INPUT_BITWIDTH-1:0] matrix_input,

    // Output Operand
    output logic [`PE_OUTPUT_BITWIDTH-1:0] vector_output


);

    // START IMPLEMENTATION

    // Single-cycle MAC: multiply and add into the accumulator in the same
    // cycle. This is the lower-power shared-multiplier design used to
    // compare against the pipelined PE.
    logic [`PE_ACCUMULATION_BITWIDTH-1:0] acc_q, acc_d;
    logic [`PE_OUTPUT_BITWIDTH-1:0]       out_q, out_d;

    logic signed [16:0] mul_a [4];
    logic signed [16:0] mul_b [4];
    logic signed [33:0] mul_p [4];

    genvar gi;
    generate
        for (gi = 0; gi < 4; gi++) begin : g_mul
            shared_mul17 u_mul (
                .a(mul_a[gi]),
                .b(mul_b[gi]),
                .p(mul_p[gi])
            );
        end
    endgenerate

    // Combinational: look at the instruction and the two inputs, and decide what the acucmulator and output should be next
    // Lane 0 is always the least significant bits.
    // for INT8, you have four lanes where Input lane i is bits [8*i +: 8],  acc lane i is [16*i +: 16]. So lane 0 is vector[7:0] and acc[15:0], lane 1 is vector[15:8] and acc[31:16].
    // for INT16, you have two lanes.  Input [16*i +: 16], acc [32*i +: 32].
    // for INT32, you have one lane.   Input [31:0], acc [63:0].

    always_comb begin
        logic signed [7:0]  a8, b8;
        logic signed [15:0] acc16, rnd16;
        logic [15:0]        mask16, half16, low16;

        logic signed [15:0] a16, b16;
        logic signed [31:0] acc32, rnd32;
        logic [31:0]        mask32, half32, low32;

        logic signed [31:0] a32, b32;
        logic signed [63:0] acc64, rnd64, prod64;
        logic [63:0]        mask64, half64, low64;

        acc_d = acc_q;
        out_d = out_q;
        for (int i = 0; i < 4; i++) begin
            mul_a[i] = '0;
            mul_b[i] = '0;
        end
        if (pe_inst_valid) begin
            case (pe_inst.mode)
                `MODE_INT8: begin
                    if (pe_inst.opcode == `PE_RND_OPCODE) begin
                        for (int i = 0; i < 4; i++) begin
                            acc16 = acc_q[i*16 +: 16];
                            if (pe_inst.value == 0)
                                rnd16 = acc16;
                            else if (pe_inst.value >= 16)
                                rnd16 = '0;
                            else begin
                                mask16 = (16'd1 << pe_inst.value) - 16'd1;
                                half16 = 16'd1 << (pe_inst.value - 5'd1);
                                low16  = acc16 & mask16;
                                rnd16  = acc16 >>> pe_inst.value;
                                if (low16 > half16 || (low16 == half16 && rnd16[0]))
                                    rnd16 = rnd16 + 16'sd1;
                            end
                            acc_d[i*16 +: 16] = rnd16;
                        end
                    end else if (pe_inst.opcode == `PE_MAC_OPCODE) begin
                        case (pe_inst.value)
                            `PE_MAC_VALUE: begin
                                for (int i = 0; i < 4; i++) begin
                                    a8       = vector_input[i*8 +: 8];
                                    b8       = matrix_input[i*8 +: 8];
                                    mul_a[i] = {{9{a8[7]}}, a8};
                                    mul_b[i] = {{9{b8[7]}}, b8};
                                    acc16    = acc_q[i*16 +: 16];
                                    acc_d[i*16 +: 16] = acc16 + mul_p[i][15:0];
                                end
                            end
                            `PE_OUT_VALUE: begin
                                for (int i = 0; i < 4; i++) begin
                                    acc16 = acc_q[i*16 +: 16];
                                    if (acc16 > 16'sd127)
                                        out_d[i*8 +: 8] = 8'sd127;
                                    else if (acc16 < -16'sd128)
                                        out_d[i*8 +: 8] = 8'h80;
                                    else
                                        out_d[i*8 +: 8] = acc16[7:0];
                                end
                            end
                            `PE_PASS_VALUE: begin
                                for (int i = 0; i < 4; i++) begin
                                    a8 = vector_input[i*8 +: 8];
                                    acc_d[i*16 +: 16] = {{8{a8[7]}}, a8};
                                end
                            end
                            `PE_CLR_VALUE: begin
                                acc_d = '0;
                                out_d = '0;
                            end
                            default: ; // NOP
                        endcase
                    end
                end

                `MODE_INT16: begin
                    if (pe_inst.opcode == `PE_RND_OPCODE) begin
                        for (int i = 0; i < 2; i++) begin
                            acc32 = acc_q[i*32 +: 32];
                            if (pe_inst.value == 0)
                                rnd32 = acc32;
                            else if (pe_inst.value >= 32)
                                rnd32 = '0;
                            else begin
                                mask32 = (32'd1 << pe_inst.value) - 32'd1;
                                half32 = 32'd1 << (pe_inst.value - 5'd1);
                                low32  = acc32 & mask32;
                                rnd32  = acc32 >>> pe_inst.value;
                                if (low32 > half32 || (low32 == half32 && rnd32[0]))
                                    rnd32 = rnd32 + 32'sd1;
                            end
                            acc_d[i*32 +: 32] = rnd32;
                        end
                    end else if (pe_inst.opcode == `PE_MAC_OPCODE) begin
                        case (pe_inst.value)
                            `PE_MAC_VALUE: begin
                                for (int i = 0; i < 2; i++) begin
                                    a16      = vector_input[i*16 +: 16];
                                    b16      = matrix_input[i*16 +: 16];
                                    mul_a[i] = {a16[15], a16};
                                    mul_b[i] = {b16[15], b16};
                                    acc32    = acc_q[i*32 +: 32];
                                    acc_d[i*32 +: 32] = acc32 + mul_p[i][31:0];
                                end
                            end
                            `PE_OUT_VALUE: begin
                                for (int i = 0; i < 2; i++) begin
                                    acc32 = acc_q[i*32 +: 32];
                                    if (acc32 > 32'sd32767)
                                        out_d[i*16 +: 16] = 16'sd32767;
                                    else if (acc32 < -32'sd32768)
                                        out_d[i*16 +: 16] = 16'h8000;
                                    else
                                        out_d[i*16 +: 16] = acc32[15:0];
                                end
                            end
                            `PE_PASS_VALUE: begin
                                for (int i = 0; i < 2; i++) begin
                                    a16 = vector_input[i*16 +: 16];
                                    acc_d[i*32 +: 32] = {{16{a16[15]}}, a16};
                                end
                            end
                            `PE_CLR_VALUE: begin
                                acc_d = '0;
                                out_d = '0;
                            end
                            default: ; // NOP
                        endcase
                    end
                end

                `MODE_INT32: begin
                    if (pe_inst.opcode == `PE_RND_OPCODE) begin
                        acc64 = acc_q;
                        if (pe_inst.value == 0)
                            rnd64 = acc64;
                        else begin
                            mask64 = (64'd1 << pe_inst.value) - 64'd1;
                            half64 = 64'd1 << (pe_inst.value - 5'd1);
                            low64  = acc64 & mask64;
                            rnd64  = acc64 >>> pe_inst.value;
                            if (low64 > half64 || (low64 == half64 && rnd64[0]))
                                rnd64 = rnd64 + 64'sd1;
                        end
                        acc_d = rnd64;
                    end else if (pe_inst.opcode == `PE_MAC_OPCODE) begin
                        case (pe_inst.value)
                            `PE_MAC_VALUE: begin
                                a32 = vector_input;
                                b32 = matrix_input;

                                mul_a[0] = {1'b0, a32[15:0]};
                                mul_b[0] = {1'b0, b32[15:0]};

                                mul_a[1] = {a32[31], a32[31:16]};
                                mul_b[1] = {1'b0, b32[15:0]};

                                mul_a[2] = {1'b0, a32[15:0]};
                                mul_b[2] = {b32[31], b32[31:16]};

                                mul_a[3] = {a32[31], a32[31:16]};
                                mul_b[3] = {b32[31], b32[31:16]};

                                prod64 = {mul_p[3][31:0], 32'b0}
                                       + {{16{mul_p[1][31]}}, mul_p[1][31:0], 16'b0}
                                       + {{16{mul_p[2][31]}}, mul_p[2][31:0], 16'b0}
                                       + {32'b0, mul_p[0][31:0]};
                                acc64 = acc_q;
                                acc_d = acc64 + prod64;
                            end
                            `PE_OUT_VALUE: begin
                                acc64 = acc_q;
                                if (acc64 > 64'sd2147483647)
                                    out_d = 32'sd2147483647;
                                else if (acc64 < -64'sd2147483648)
                                    out_d = 32'h80000000;
                                else
                                    out_d = acc64[31:0];
                            end
                            `PE_PASS_VALUE: begin
                                a32   = vector_input;
                                acc_d = {{32{a32[31]}}, a32};
                            end
                            `PE_CLR_VALUE: begin
                                acc_d = '0;
                                out_d = '0;
                            end
                            default: ; // NOP
                        endcase
                    end
                end

                default: ; // unused mode: leave acc and output unchanged
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc_q <= '0;
            out_q <= '0;
        end else begin
            acc_q <= acc_d;
            out_q <= out_d;
        end
    end

    assign vector_output = out_q;

    // END IMPLEMENTATION

endmodule
