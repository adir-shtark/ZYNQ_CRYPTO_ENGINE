`timescale 1ns / 1ps

// Iterative SHA-256 compression. One round per clock.
module sha256_core (
    input  logic         clk,
    input  logic         rst,
    input  logic         init,
    input  logic         start,
    input  logic [511:0] block,
    output logic [255:0] digest,
    output logic         busy,
    output logic         done
);
  localparam logic [31:0] K[64] = '{
    32'h428a2f98, 32'h71374491, 32'hb5c0fbcf, 32'he9b5dba5,
    32'h3956c25b, 32'h59f111f1, 32'h923f82a4, 32'hab1c5ed5,
    32'hd807aa98, 32'h12835b01, 32'h243185be, 32'h550c7dc3,
    32'h72be5d74, 32'h80deb1fe, 32'h9bdc06a7, 32'hc19bf174,
    32'he49b69c1, 32'hefbe4786, 32'h0fc19dc6, 32'h240ca1cc,
    32'h2de92c6f, 32'h4a7484aa, 32'h5cb0a9dc, 32'h76f988da,
    32'h983e5152, 32'ha831c66d, 32'hb00327c8, 32'hbf597fc7,
    32'hc6e00bf3, 32'hd5a79147, 32'h06ca6351, 32'h14292967,
    32'h27b70a85, 32'h2e1b2138, 32'h4d2c6dfc, 32'h53380d13,
    32'h650a7354, 32'h766a0abb, 32'h81c2c92e, 32'h92722c85,
    32'ha2bfe8a1, 32'ha81a664b, 32'hc24b8b70, 32'hc76c51a3,
    32'hd192e819, 32'hd6990624, 32'hf40e3585, 32'h106aa070,
    32'h19a4c116, 32'h1e376c08, 32'h2748774c, 32'h34b0bcb5,
    32'h391c0cb3, 32'h4ed8aa4a, 32'h5b9cca4f, 32'h682e6ff3,
    32'h748f82ee, 32'h78a5636f, 32'h84c87814, 32'h8cc70208,
    32'h90befffa, 32'ha4506ceb, 32'hbef9a3f7, 32'hc67178f2
  };

  function automatic [31:0] rotr(input [31:0] x, input int n);
    rotr = (x >> n) | (x << (32 - n));
  endfunction

  typedef enum logic [1:0] {ST_IDLE, ST_SCHED, ST_ROUND, ST_ADD} state_t;
  state_t state;

  logic [31:0] h0, h1, h2, h3, h4, h5, h6, h7;
  logic [31:0] a, b, c, d, e, f, g, h;
  logic [31:0] w[64];
  logic [6:0]  t;
  integer i;

  always_ff @(posedge clk) begin
    if (rst) begin
      state  <= ST_IDLE;
      busy   <= 1'b0;
      done   <= 1'b0;
      digest <= 256'd0;
      t      <= 7'd0;
      h0 <= 32'h6a09e667; h1 <= 32'hbb67ae85; h2 <= 32'h3c6ef372; h3 <= 32'ha54ff53a;
      h4 <= 32'h510e527f; h5 <= 32'h9b05688c; h6 <= 32'h1f83d9ab; h7 <= 32'h5be0cd19;
      a <= 32'd0; b <= 32'd0; c <= 32'd0; d <= 32'd0;
      e <= 32'd0; f <= 32'd0; g <= 32'd0; h <= 32'd0;
      for (i = 0; i < 64; i = i + 1) w[i] <= 32'd0;
    end else begin
      done <= 1'b0;
      if (init) begin
        h0 <= 32'h6a09e667; h1 <= 32'hbb67ae85; h2 <= 32'h3c6ef372; h3 <= 32'ha54ff53a;
        h4 <= 32'h510e527f; h5 <= 32'h9b05688c; h6 <= 32'h1f83d9ab; h7 <= 32'h5be0cd19;
        digest <= {
          32'h6a09e667, 32'hbb67ae85, 32'h3c6ef372, 32'ha54ff53a,
          32'h510e527f, 32'h9b05688c, 32'h1f83d9ab, 32'h5be0cd19
        };
      end

      unique case (state)
        ST_IDLE: begin
          busy <= 1'b0;
          if (start) begin
            busy <= 1'b1;
            for (i = 0; i < 16; i = i + 1)
              w[i] <= block[511 - i*32 -: 32];
            t     <= 7'd16;
            state <= ST_SCHED;
          end
        end

        ST_SCHED: begin
          logic [31:0] s0, s1;
          s0 = rotr(w[t-15], 7) ^ rotr(w[t-15], 18) ^ (w[t-15] >> 3);
          s1 = rotr(w[t-2], 17) ^ rotr(w[t-2], 19) ^ (w[t-2] >> 10);
          w[t] <= w[t-16] + s0 + w[t-7] + s1;
          if (t == 7'd63) begin
            a <= h0; b <= h1; c <= h2; d <= h3;
            e <= h4; f <= h5; g <= h6; h <= h7;
            t <= 7'd0;
            state <= ST_ROUND;
          end else begin
            t <= t + 7'd1;
          end
        end

        ST_ROUND: begin
          logic [31:0] S1, ch, temp1, S0, maj, temp2;
          S1    = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
          ch    = (e & f) ^ ((~e) & g);
          temp1 = h + S1 + ch + K[t] + w[t];
          S0    = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
          maj   = (a & b) ^ (a & c) ^ (b & c);
          temp2 = S0 + maj;
          h <= g;
          g <= f;
          f <= e;
          e <= d + temp1;
          d <= c;
          c <= b;
          b <= a;
          a <= temp1 + temp2;
          if (t == 7'd63)
            state <= ST_ADD;
          else
            t <= t + 7'd1;
        end

        ST_ADD: begin
          h0 <= h0 + a; h1 <= h1 + b; h2 <= h2 + c; h3 <= h3 + d;
          h4 <= h4 + e; h5 <= h5 + f; h6 <= h6 + g; h7 <= h7 + h;
          digest <= {h0 + a, h1 + b, h2 + c, h3 + d, h4 + e, h5 + f, h6 + g, h7 + h};
          busy  <= 1'b0;
          done  <= 1'b1;
          state <= ST_IDLE;
        end

        default: state <= ST_IDLE;
      endcase
    end
  end
endmodule
