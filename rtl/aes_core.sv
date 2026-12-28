`timescale 1ns / 1ps

// Iterative AES-128/256 core. One round per clock after key expansion.
// Block and key use FIPS-197 byte order: [127:120] is byte 0.
module aes_core (
    input  logic         clk,
    input  logic         rst,
    input  logic         start,
    input  logic         decrypt,
    input  logic         key_256,
    input  logic [255:0] key,
    input  logic [127:0] block_in,
    output logic [127:0] block_out,
    output logic         busy,
    output logic         done
);
  import aes_pkg::*;

  typedef enum logic [2:0] {ST_IDLE, ST_EXPAND, ST_INIT, ST_ROUND, ST_DONE} state_t;
  state_t state;

  logic [31:0] w[60];
  logic [127:0] rk[15];
  logic [127:0] st;
  logic [3:0]  round;
  logic [3:0]  nr;
  logic [5:0]  exp_i;
  logic [5:0]  nk;
  logic        dec_r;
  logic        k256_r;

  integer i;

  always_ff @(posedge clk) begin
    if (rst) begin
      state     <= ST_IDLE;
      busy      <= 1'b0;
      done      <= 1'b0;
      block_out <= 128'd0;
      round     <= 4'd0;
      exp_i     <= 6'd0;
      nr        <= 4'd10;
      nk        <= 6'd4;
      dec_r     <= 1'b0;
      k256_r    <= 1'b0;
      st        <= 128'd0;
      for (i = 0; i < 60; i = i + 1) w[i] <= 32'd0;
      for (i = 0; i < 15; i = i + 1) rk[i] <= 128'd0;
    end else begin
      done <= 1'b0;
      unique case (state)
        ST_IDLE: begin
          busy <= 1'b0;
          if (start) begin
            busy   <= 1'b1;
            dec_r  <= decrypt;
            k256_r <= key_256;
            nr     <= key_256 ? 4'd14 : 4'd10;
            nk     <= key_256 ? 6'd8 : 6'd4;
            // AES-128 key is key[127:0] with FIPS byte order in [127:120].
            // AES-256 key is key[255:0].
            if (key_256) begin
              w[0] <= key[255:224];
              w[1] <= key[223:192];
              w[2] <= key[191:160];
              w[3] <= key[159:128];
              w[4] <= key[127:96];
              w[5] <= key[95:64];
              w[6] <= key[63:32];
              w[7] <= key[31:0];
            end else begin
              w[0] <= key[127:96];
              w[1] <= key[95:64];
              w[2] <= key[63:32];
              w[3] <= key[31:0];
            end
            exp_i <= key_256 ? 6'd8 : 6'd4;
            st    <= block_in;
            state <= ST_EXPAND;
          end
        end

        ST_EXPAND: begin
          if (exp_i < ((k256_r ? 6'd60 : 6'd44))) begin
            logic [31:0] temp;
            temp = w[exp_i - 1];
            if (k256_r) begin
              if (exp_i[2:0] == 3'd0)
                temp = sub_word(rot_word(temp)) ^ {rcon(exp_i >> 3), 24'd0};
              else if (exp_i[2:0] == 3'd4)
                temp = sub_word(temp);
            end else begin
              if (exp_i[1:0] == 2'd0)
                temp = sub_word(rot_word(temp)) ^ {rcon(exp_i >> 2), 24'd0};
            end
            w[exp_i] <= w[exp_i - nk] ^ temp;
            exp_i    <= exp_i + 6'd1;
          end else begin
            for (i = 0; i < 15; i = i + 1)
              rk[i] <= {w[4*i], w[4*i+1], w[4*i+2], w[4*i+3]};
            state <= ST_INIT;
          end
        end

        ST_INIT: begin
          if (dec_r)
            st <= st ^ rk[nr];
          else
            st <= st ^ rk[0];
          round <= 4'd1;
          state <= ST_ROUND;
        end

        ST_ROUND: begin
          if (!dec_r) begin
            if (round < nr)
              st <= mix_columns(shift_rows(sub_bytes(st))) ^ rk[round];
            else
              st <= shift_rows(sub_bytes(st)) ^ rk[nr];
          end else begin
            if (round < nr)
              st <= inv_mix_columns(inv_sub_bytes(inv_shift_rows(st)) ^ rk[nr - round]);
            else
              st <= inv_sub_bytes(inv_shift_rows(st)) ^ rk[0];
          end

          if (round == nr)
            state <= ST_DONE;
          else
            round <= round + 4'd1;
        end

        ST_DONE: begin
          block_out <= st;
          busy      <= 1'b0;
          done      <= 1'b1;
          state     <= ST_IDLE;
        end

        default: state <= ST_IDLE;
      endcase
    end
  end
endmodule
