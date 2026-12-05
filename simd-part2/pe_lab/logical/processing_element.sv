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

    // 3-stage in-order PE pipeline with explicit load enables for clock gating:
    //   S1: register instruction + operands
    //   S2: shared multipliers (+ INT32 partial-product fold) -> packed product
    //   S3: only stage that updates acc_q / out_q (MAC/OUT/RND/PASS/CLR)

    // ------------------------------------------------------------------
    // Stage 1 registers
    // ------------------------------------------------------------------
    pe_inst_t                              s1_inst_q;
    logic                                  s1_valid_q;
    logic [`PE_INPUT_BITWIDTH-1:0]         s1_vec_q;
    logic [`PE_INPUT_BITWIDTH-1:0]         s1_mat_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1_valid_q <= 1'b0;
        end else begin
            s1_valid_q <= pe_inst_valid;
        end
    end

    // Data regs: no reset; clock-enable only on valid input.
    always_ff @(posedge clk) begin
        if (pe_inst_valid) begin
            s1_inst_q <= pe_inst;
            s1_vec_q  <= vector_input;
            s1_mat_q  <= matrix_input;
        end
    end

    // ------------------------------------------------------------------
    // Stage 2: multiply + pack product
    // ------------------------------------------------------------------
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

    logic s1_is_mac;
    logic s1_is_pass;
    assign s1_is_mac  = s1_valid_q &&
                        (s1_inst_q.opcode == `PE_MAC_OPCODE) &&
                        (s1_inst_q.value == `PE_MAC_VALUE);
    assign s1_is_pass = s1_valid_q &&
                        (s1_inst_q.opcode == `PE_MAC_OPCODE) &&
                        (s1_inst_q.value == `PE_PASS_VALUE);

    logic [`PE_ACCUMULATION_BITWIDTH-1:0] s2_prod_d;
    logic signed [7:0]  a8, b8;
    logic signed [15:0] a16, b16;
    logic signed [31:0] a32, b32;
    logic signed [63:0] prod64;

    always_comb begin
        for (int i = 0; i < 4; i++) begin
            mul_a[i] = '0;
            mul_b[i] = '0;
        end
        s2_prod_d = '0;
        a8  = '0; b8  = '0;
        a16 = '0; b16 = '0;
        a32 = '0; b32 = '0;
        prod64 = '0;

        // Multiplier operand setup from S1 registered inputs.
        // Non-MAC ops leave multipliers at 0 (operand isolation).
        if (s1_is_mac) begin
            case (s1_inst_q.mode)
                `MODE_INT8: begin
                    for (int i = 0; i < 4; i++) begin
                        a8       = s1_vec_q[i*8 +: 8];
                        b8       = s1_mat_q[i*8 +: 8];
                        mul_a[i] = {{9{a8[7]}}, a8};
                        mul_b[i] = {{9{b8[7]}}, b8};
                        s2_prod_d[i*16 +: 16] = mul_p[i][15:0];
                    end
                end
                `MODE_INT16: begin
                    for (int i = 0; i < 2; i++) begin
                        a16      = s1_vec_q[i*16 +: 16];
                        b16      = s1_mat_q[i*16 +: 16];
                        mul_a[i] = {a16[15], a16};
                        mul_b[i] = {b16[15], b16};
                        s2_prod_d[i*32 +: 32] = mul_p[i][31:0];
                    end
                end
                `MODE_INT32: begin
                    a32 = s1_vec_q;
                    b32 = s1_mat_q;

                    mul_a[0] = {1'b0, a32[15:0]};
                    mul_b[0] = {1'b0, b32[15:0]};
                    mul_a[1] = {a32[31], a32[31:16]};
                    mul_b[1] = {1'b0, b32[15:0]};
                    mul_a[2] = {1'b0, a32[15:0]};
                    mul_b[2] = {b32[31], b32[31:16]};
                    mul_a[3] = {a32[31], a32[31:16]};
                    mul_b[3] = {b32[31], b32[31:16]};

                    // Fold INT32 partial products in S2 so the S3 acc loop
                    // is only acc + one 64-bit value.
                    prod64 = {mul_p[3][31:0], 32'b0}
                           + {{16{mul_p[1][31]}}, mul_p[1][31:0], 16'b0}
                           + {{16{mul_p[2][31]}}, mul_p[2][31:0], 16'b0}
                           + {32'b0, mul_p[0][31:0]};
                    s2_prod_d = prod64;
                end
                default: ;
            endcase
        end
    end

    pe_inst_t                              s2_inst_q;
    logic                                  s2_valid_q;
    logic [`PE_INPUT_BITWIDTH-1:0]         s2_vec_q;
    logic [`PE_ACCUMULATION_BITWIDTH-1:0]  s2_prod_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s2_valid_q <= 1'b0;
        end else begin
            s2_valid_q <= s1_valid_q;
        end
    end

    // Instruction always needed for a valid op; product only for MAC;
    // vector only for PASS.
    always_ff @(posedge clk) begin
        if (s1_valid_q) begin
            s2_inst_q <= s1_inst_q;
        end
        if (s1_is_mac) begin
            s2_prod_q <= s2_prod_d;
        end
        if (s1_is_pass) begin
            s2_vec_q <= s1_vec_q;
        end
    end

    // ------------------------------------------------------------------
    // Stage 3: accumulate / OUT / RND / PASS / CLR
    // ------------------------------------------------------------------
    logic [`PE_ACCUMULATION_BITWIDTH-1:0] acc_q, acc_d;
    logic [`PE_OUTPUT_BITWIDTH-1:0]       out_q, out_d;
    logic                                 acc_en;
    logic                                 out_en;

    always_comb begin
        logic signed [7:0]  a8_s3;
        logic signed [15:0] acc16, rnd16;
        logic [15:0]        mask16, half16, low16;

        logic signed [15:0] a16_s3;
        logic signed [31:0] acc32, rnd32;
        logic [31:0]        mask32, half32, low32;

        logic signed [31:0] a32_s3;
        logic signed [63:0] acc64, rnd64;
        logic [63:0]        mask64, half64, low64;

        acc_d  = acc_q;
        out_d  = out_q;
        acc_en = 1'b0;
        out_en = 1'b0;
        a8_s3 = '0;
        a16_s3 = '0;
        a32_s3 = '0;

        if (s2_valid_q) begin
            case (s2_inst_q.mode)
                `MODE_INT8: begin
                    if (s2_inst_q.opcode == `PE_RND_OPCODE) begin
                        acc_en = 1'b1;
                        for (int i = 0; i < 4; i++) begin
                            acc16 = acc_q[i*16 +: 16];
                            if (s2_inst_q.value == 0)
                                rnd16 = acc16;
                            else if (s2_inst_q.value >= 16)
                                rnd16 = '0;
                            else begin
                                mask16 = (16'd1 << s2_inst_q.value) - 16'd1;
                                half16 = 16'd1 << (s2_inst_q.value - 5'd1);
                                low16  = acc16 & mask16;
                                rnd16  = acc16 >>> s2_inst_q.value;
                                if (low16 > half16 || (low16 == half16 && rnd16[0]))
                                    rnd16 = rnd16 + 16'sd1;
                            end
                            acc_d[i*16 +: 16] = rnd16;
                        end
                    end else if (s2_inst_q.opcode == `PE_MAC_OPCODE) begin
                        case (s2_inst_q.value)
                            `PE_MAC_VALUE: begin
                                acc_en = 1'b1;
                                for (int i = 0; i < 4; i++) begin
                                    acc16 = acc_q[i*16 +: 16];
                                    acc_d[i*16 +: 16] = acc16 + s2_prod_q[i*16 +: 16];
                                end
                            end
                            `PE_OUT_VALUE: begin
                                out_en = 1'b1;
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
                                acc_en = 1'b1;
                                for (int i = 0; i < 4; i++) begin
                                    a8_s3 = s2_vec_q[i*8 +: 8];
                                    acc_d[i*16 +: 16] = {{8{a8_s3[7]}}, a8_s3};
                                end
                            end
                            `PE_CLR_VALUE: begin
                                // CLR must enable BOTH acc and out.
                                acc_en = 1'b1;
                                out_en = 1'b1;
                                acc_d = '0;
                                out_d = '0;
                            end
                            default: ; // NOP
                        endcase
                    end
                end

                `MODE_INT16: begin
                    if (s2_inst_q.opcode == `PE_RND_OPCODE) begin
                        acc_en = 1'b1;
                        for (int i = 0; i < 2; i++) begin
                            acc32 = acc_q[i*32 +: 32];
                            if (s2_inst_q.value == 0)
                                rnd32 = acc32;
                            else if (s2_inst_q.value >= 32)
                                rnd32 = '0;
                            else begin
                                mask32 = (32'd1 << s2_inst_q.value) - 32'd1;
                                half32 = 32'd1 << (s2_inst_q.value - 5'd1);
                                low32  = acc32 & mask32;
                                rnd32  = acc32 >>> s2_inst_q.value;
                                if (low32 > half32 || (low32 == half32 && rnd32[0]))
                                    rnd32 = rnd32 + 32'sd1;
                            end
                            acc_d[i*32 +: 32] = rnd32;
                        end
                    end else if (s2_inst_q.opcode == `PE_MAC_OPCODE) begin
                        case (s2_inst_q.value)
                            `PE_MAC_VALUE: begin
                                acc_en = 1'b1;
                                for (int i = 0; i < 2; i++) begin
                                    acc32 = acc_q[i*32 +: 32];
                                    acc_d[i*32 +: 32] = acc32 + s2_prod_q[i*32 +: 32];
                                end
                            end
                            `PE_OUT_VALUE: begin
                                out_en = 1'b1;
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
                                acc_en = 1'b1;
                                for (int i = 0; i < 2; i++) begin
                                    a16_s3 = s2_vec_q[i*16 +: 16];
                                    acc_d[i*32 +: 32] = {{16{a16_s3[15]}}, a16_s3};
                                end
                            end
                            `PE_CLR_VALUE: begin
                                acc_en = 1'b1;
                                out_en = 1'b1;
                                acc_d = '0;
                                out_d = '0;
                            end
                            default: ; // NOP
                        endcase
                    end
                end

                `MODE_INT32: begin
                    if (s2_inst_q.opcode == `PE_RND_OPCODE) begin
                        acc_en = 1'b1;
                        acc64 = acc_q;
                        if (s2_inst_q.value == 0)
                            rnd64 = acc64;
                        else begin
                            mask64 = (64'd1 << s2_inst_q.value) - 64'd1;
                            half64 = 64'd1 << (s2_inst_q.value - 5'd1);
                            low64  = acc64 & mask64;
                            rnd64  = acc64 >>> s2_inst_q.value;
                            if (low64 > half64 || (low64 == half64 && rnd64[0]))
                                rnd64 = rnd64 + 64'sd1;
                        end
                        acc_d = rnd64;
                    end else if (s2_inst_q.opcode == `PE_MAC_OPCODE) begin
                        case (s2_inst_q.value)
                            `PE_MAC_VALUE: begin
                                acc_en = 1'b1;
                                acc64 = acc_q;
                                acc_d = acc64 + s2_prod_q;
                            end
                            `PE_OUT_VALUE: begin
                                out_en = 1'b1;
                                acc64 = acc_q;
                                if (acc64 > 64'sd2147483647)
                                    out_d = 32'sd2147483647;
                                else if (acc64 < -64'sd2147483648)
                                    out_d = 32'h80000000;
                                else
                                    out_d = acc64[31:0];
                            end
                            `PE_PASS_VALUE: begin
                                acc_en = 1'b1;
                                a32_s3 = s2_vec_q;
                                acc_d  = {{32{a32_s3[31]}}, a32_s3};
                            end
                            `PE_CLR_VALUE: begin
                                acc_en = 1'b1;
                                out_en = 1'b1;
                                acc_d = '0;
                                out_d = '0;
                            end
                            default: ; // NOP
                        endcase
                    end
                end

                default: ;
            endcase
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc_q <= '0;
        end else if (acc_en) begin
            acc_q <= acc_d;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_q <= '0;
        end else if (out_en) begin
            out_q <= out_d;
        end
    end

    assign vector_output = out_q;

    // END IMPLEMENTATION

endmodule
