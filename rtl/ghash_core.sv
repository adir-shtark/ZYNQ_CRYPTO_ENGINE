`timescale 1ns / 1ps

// Bit-serial GHASH multiply over GF(2^128), NIST SP 800-38D bit numbering.
module ghash_core (
    input  logic         clk,
    input  logic         rst,
    input  logic         start,
    input  logic [127:0] h,
    input  logic [127:0] x,
    input  logic [127:0] y_in,
    output logic [127:0] y_out,
    output logic         busy,
    output logic         done
);
  typedef enum logic [1:0] {ST_IDLE, ST_MUL, ST_DONE} state_t;
  state_t state;

  logic [127:0] z, v, hin;
  logic [7:0]   bit_i;
  logic [127:0] x_r;

  always_ff @(posedge clk) begin
    if (rst) begin
      state <= ST_IDLE;
      busy  <= 1'b0;
      done  <= 1'b0;
      y_out <= 128'd0;
      z     <= 128'd0;
      v     <= 128'd0;
      hin   <= 128'd0;
      bit_i <= 8'd0;
      x_r   <= 128'd0;
    end else begin
      done <= 1'b0;
      unique case (state)
        ST_IDLE: begin
          busy <= 1'b0;
          if (start) begin
            busy  <= 1'b1;
            hin   <= h;
            x_r   <= x ^ y_in;
            z     <= 128'd0;
            v     <= h;
            bit_i <= 8'd0;
            state <= ST_MUL;
          end
        end

        ST_MUL: begin
          logic [127:0] z_n, v_n;
          z_n = z;
          if (x_r[127 - bit_i])
            z_n = z ^ v;
          if (v[0] == 1'b0)
            v_n = {1'b0, v[127:1]};
          else
            v_n = {1'b0, v[127:1]} ^ 128'he1000000_00000000_00000000_00000000;
          z <= z_n;
          v <= v_n;
          if (bit_i == 8'd127) begin
            y_out <= z_n;
            state <= ST_DONE;
          end else begin
            bit_i <= bit_i + 8'd1;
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
