`timescale 1ns / 1ps

// Ring-oscillator TRNG for FPGA. Simulation uses a free-running model because
// zero-delay RTL cannot oscillate. This is an educational entropy source,
// not a certified SP 800-90B implementation.
module trng (
    input  logic        clk,
    input  logic        rst,
    input  logic        read_pulse,
    output logic [31:0] data,
    output logic        valid,
    output logic        health_fail
);
`ifdef SYNTHESIS
  (* DONT_TOUCH = "true" *) logic [16:0] ro0;
  (* DONT_TOUCH = "true" *) logic [20:0] ro1;
  (* DONT_TOUCH = "true" *) logic [24:0] ro2;
  (* DONT_TOUCH = "true" *) logic [28:0] ro3;

  assign ro0[0] = ~ro0[16];
  assign ro1[0] = ~ro1[20];
  assign ro2[0] = ~ro2[24];
  assign ro3[0] = ~ro3[28];

  genvar gi;
  generate
    for (gi = 0; gi < 16; gi = gi + 1) begin : g_ro0
      (* DONT_TOUCH = "true" *) assign ro0[gi+1] = ~ro0[gi];
    end
    for (gi = 0; gi < 20; gi = gi + 1) begin : g_ro1
      (* DONT_TOUCH = "true" *) assign ro1[gi+1] = ~ro1[gi];
    end
    for (gi = 0; gi < 24; gi = gi + 1) begin : g_ro2
      (* DONT_TOUCH = "true" *) assign ro2[gi+1] = ~ro2[gi];
    end
    for (gi = 0; gi < 28; gi = gi + 1) begin : g_ro3
      (* DONT_TOUCH = "true" *) assign ro3[gi+1] = ~ro3[gi];
    end
  endgenerate

  logic raw;
  always_ff @(posedge clk) begin
    raw <= ro0[16] ^ ro1[20] ^ ro2[24] ^ ro3[28];
  end
`else
  logic [31:0] lfsr;
  logic raw;
  always_ff @(posedge clk) begin
    if (rst)
      lfsr <= 32'hACE1_1235;
    else
      lfsr <= {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
  end
  always_ff @(posedge clk) begin
    raw <= lfsr[0] ^ lfsr[3] ^ lfsr[7];
  end
`endif

  logic [31:0] shift;
  logic [5:0]  bit_cnt;
  logic [15:0] same_cnt;
  logic        last_raw;

  always_ff @(posedge clk) begin
    if (rst) begin
      shift       <= 32'd0;
      bit_cnt     <= 6'd0;
      data        <= 32'd0;
      valid       <= 1'b0;
      health_fail <= 1'b0;
      same_cnt    <= 16'd0;
      last_raw    <= 1'b0;
    end else begin
      shift    <= {shift[30:0], raw};
      last_raw <= raw;
      if (raw == last_raw)
        same_cnt <= same_cnt + 16'd1;
      else
        same_cnt <= 16'd0;
      if (same_cnt > 16'd1024)
        health_fail <= 1'b1;

      if (bit_cnt == 6'd31) begin
        bit_cnt <= 6'd0;
        data    <= {shift[30:0], raw} ^ {shift[15:0], shift[31:16]};
        valid   <= 1'b1;
      end else begin
        bit_cnt <= bit_cnt + 6'd1;
        if (read_pulse)
          valid <= 1'b0;
      end
    end
  end
endmodule
