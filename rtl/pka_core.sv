`timescale 1ns / 1ps

// Educational 256-bit public-key accelerator.
// Modular add, multiply, inverse (Fermat), and exponentiation.
// Production RSA/ECC uses larger moduli and a Montgomery datapath;
// this core shows the SoC integration and the field arithmetic.
module pka_core (
    input  logic         clk,
    input  logic         rst,
    input  logic         start,
    input  logic [3:0]   opcode,
    input  logic [255:0] a,
    input  logic [255:0] b,
    input  logic [255:0] n,
    output logic [255:0] r,
    output logic         busy,
    output logic         done,
    output logic         error
);
  import crypto_pkg::*;

  typedef enum logic [3:0] {
    ST_IDLE, ST_CHECK, ST_REDUCE_A, ST_REDUCE_B, ST_ADD,
    ST_MUL_INIT, ST_MUL_RUN, ST_EXP_DISP, ST_EXP_AFTER_MUL,
    ST_SQ_INIT, ST_SQ_RUN, ST_DONE
  } state_t;
  state_t state;

  logic [255:0] acc, base, exp, modn, aa, bb;
  logic [255:0] mul_a, mul_b, mul_r;
  logic [8:0]   bit_i;
  logic [3:0]   op_r;

  function automatic [255:0] mod_add(input [255:0] x, input [255:0] y, input [255:0] m);
    logic [256:0] s;
    s = {1'b0, x} + {1'b0, y};
    if (s >= {1'b0, m})
      mod_add = s[255:0] - m;
    else
      mod_add = s[255:0];
  endfunction

  always_ff @(posedge clk) begin
    if (rst) begin
      state <= ST_IDLE;
      busy  <= 1'b0;
      done  <= 1'b0;
      error <= 1'b0;
      r     <= 256'd0;
      acc   <= 256'd0;
      base  <= 256'd0;
      exp   <= 256'd0;
      modn  <= 256'd0;
      aa    <= 256'd0;
      bb    <= 256'd0;
      mul_a <= 256'd0;
      mul_b <= 256'd0;
      mul_r <= 256'd0;
      bit_i <= 9'd0;
      op_r  <= 4'd0;
    end else begin
      done <= 1'b0;
      unique case (state)
        ST_IDLE: begin
          busy  <= 1'b0;
          error <= 1'b0;
          if (start) begin
            busy  <= 1'b1;
            op_r  <= opcode;
            modn  <= n;
            aa    <= a;
            bb    <= b;
            state <= ST_CHECK;
          end
        end

        ST_CHECK: begin
          if (modn[255] == 1'b0) begin
            error <= 1'b1;
            state <= ST_DONE;
          end else begin
            state <= ST_REDUCE_A;
          end
        end

        ST_REDUCE_A: begin
          if (aa >= modn)
            aa <= aa - modn;
          else
            state <= ST_REDUCE_B;
        end

        ST_REDUCE_B: begin
          if (op_r == PKA_MODADD && bb >= modn) begin
            bb <= bb - modn;
          end else if (op_r == PKA_MODADD) begin
            state <= ST_ADD;
          end else if (op_r == PKA_MODMUL) begin
            state <= ST_MUL_INIT;
          end else if (op_r == PKA_MODEXP) begin
            acc   <= 256'd1;
            base  <= aa;
            exp   <= bb;
            state <= ST_EXP_DISP;
          end else if (op_r == PKA_MODINV) begin
            acc   <= 256'd1;
            base  <= aa;
            exp   <= modn - 256'd2;
            state <= ST_EXP_DISP;
          end else begin
            error <= 1'b1;
            state <= ST_DONE;
          end
        end

        ST_ADD: begin
          r     <= mod_add(aa, bb, modn);
          state <= ST_DONE;
        end

        ST_MUL_INIT: begin
          mul_a <= aa;
          mul_b <= bb;
          mul_r <= 256'd0;
          bit_i <= 9'd0;
          state <= ST_MUL_RUN;
        end

        ST_MUL_RUN: begin
          logic [255:0] next_r, next_a;
          next_r = mul_r;
          if (mul_b[0])
            next_r = mod_add(mul_r, mul_a, modn);
          next_a = mod_add(mul_a, mul_a, modn);
          mul_r <= next_r;
          mul_a <= next_a;
          mul_b <= {1'b0, mul_b[255:1]};
          if (bit_i == 9'd255) begin
            if (op_r == PKA_MODMUL) begin
              r     <= next_r;
              state <= ST_DONE;
            end else if (state == ST_MUL_RUN && op_r != PKA_MODMUL) begin
              // unreachable for MODMUL-only path; exponent uses SQ/AFTER states
              r     <= next_r;
              state <= ST_DONE;
            end
          end else begin
            bit_i <= bit_i + 9'd1;
          end
        end

        ST_EXP_DISP: begin
          if (exp == 256'd0) begin
            r     <= acc;
            state <= ST_DONE;
          end else if (exp[0]) begin
            mul_a <= acc;
            mul_b <= base;
            mul_r <= 256'd0;
            bit_i <= 9'd0;
            state <= ST_EXP_AFTER_MUL;
          end else begin
            mul_a <= base;
            mul_b <= base;
            mul_r <= 256'd0;
            bit_i <= 9'd0;
            state <= ST_SQ_RUN;
          end
        end

        ST_EXP_AFTER_MUL: begin
          logic [255:0] next_r, next_a;
          next_r = mul_r;
          if (mul_b[0])
            next_r = mod_add(mul_r, mul_a, modn);
          next_a = mod_add(mul_a, mul_a, modn);
          mul_r <= next_r;
          mul_a <= next_a;
          mul_b <= {1'b0, mul_b[255:1]};
          if (bit_i == 9'd255) begin
            acc   <= next_r;
            state <= ST_SQ_INIT;
          end else begin
            bit_i <= bit_i + 9'd1;
          end
        end

        ST_SQ_INIT: begin
          mul_a <= base;
          mul_b <= base;
          mul_r <= 256'd0;
          bit_i <= 9'd0;
          state <= ST_SQ_RUN;
        end

        ST_SQ_RUN: begin
          logic [255:0] next_r, next_a;
          next_r = mul_r;
          if (mul_b[0])
            next_r = mod_add(mul_r, mul_a, modn);
          next_a = mod_add(mul_a, mul_a, modn);
          mul_r <= next_r;
          mul_a <= next_a;
          mul_b <= {1'b0, mul_b[255:1]};
          if (bit_i == 9'd255) begin
            base  <= next_r;
            exp   <= {1'b0, exp[255:1]};
            state <= ST_EXP_DISP;
          end else begin
            bit_i <= bit_i + 9'd1;
          end
        end

        ST_DONE: begin
          busy  <= 1'b0;
          done  <= 1'b1;
          state <= ST_IDLE;
        end

        default: state <= ST_IDLE;
      endcase
    end
  end
endmodule
