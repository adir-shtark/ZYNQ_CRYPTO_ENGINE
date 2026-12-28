`timescale 1ns / 1ps

// 8-slot key store. Slot contents are usable by the engines and are not
// readable over AXI. Simulated eFUSE / BBRAM / PUF roots stand in for
// Zynq device secrets, which are not exposed to custom PL as a general KEK API.
module key_store (
    input  logic         clk,
    input  logic         rst,
    input  logic         tamper,
    input  logic         load_slot,
    input  logic         zeroize_slot,
    input  logic         zeroize_all,
    input  logic         load_from_efuse,
    input  logic [2:0]   slot,
    input  logic [255:0] key_in,
    output logic [255:0] key_out,
    output logic         slot_valid,
    output logic [255:0] kek,
    output logic [31:0]  device_id
);
  // Stand-in device secrets. Replace with real eFUSE/BBRAM/PUF hooks on silicon.
  localparam logic [255:0] EFUSE_ROOT = 256'h0f1e2d3c_4b5a6978_8796a5b4_c3d2e1f0_00112233_44556677_8899aabb_ccddeeff;
  localparam logic [255:0] PUF_ROOT   = 256'ha5a5a5a5_5a5a5a5a_01234567_89abcdef_fedcba98_76543210_11111111_22222222;
  localparam logic [255:0] BBRAM_ROOT = 256'h13579bdf_2468ace0_0badc0de_deadbeef_cafebabe_8badf00d_0123fedc_ba987654;

  logic [255:0] slots[8];
  logic [7:0]   valid;
  integer i;

  assign kek       = EFUSE_ROOT ^ PUF_ROOT;
  assign device_id = EFUSE_ROOT[31:0] ^ BBRAM_ROOT[31:0];
  assign key_out   = slots[slot];
  assign slot_valid= valid[slot];

  always_ff @(posedge clk) begin
    if (rst || tamper || zeroize_all) begin
      valid <= 8'd0;
      for (i = 0; i < 8; i = i + 1) slots[i] <= 256'd0;
    end else begin
      if (zeroize_slot) begin
        slots[slot] <= 256'd0;
        valid[slot] <= 1'b0;
      end else if (load_slot) begin
        slots[slot] <= load_from_efuse ? (EFUSE_ROOT ^ {224'd0, slot, 29'd0}) : key_in;
        valid[slot] <= 1'b1;
      end
    end
  end
endmodule
