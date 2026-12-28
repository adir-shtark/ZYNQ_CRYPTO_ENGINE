`timescale 1ns / 1ps

package crypto_pkg;
  // AXI-Lite register map (byte offsets, 4 KB window)
  localparam logic [11:0] REG_CTRL       = 12'h000;
  localparam logic [11:0] REG_STATUS     = 12'h004;
  localparam logic [11:0] REG_IRQ        = 12'h008;
  localparam logic [11:0] REG_CONFIG     = 12'h00C;
  localparam logic [11:0] REG_KEY_SLOT   = 12'h010;
  localparam logic [11:0] REG_KEY_CTRL   = 12'h014;
  localparam logic [11:0] REG_LENGTH     = 12'h018;
  localparam logic [11:0] REG_SRC_ADDR   = 12'h01C;
  localparam logic [11:0] REG_DST_ADDR   = 12'h020;
  localparam logic [11:0] REG_AAD_LEN    = 12'h024;
  localparam logic [11:0] REG_TRNG_DATA  = 12'h028;
  localparam logic [11:0] REG_VERSION    = 12'h02C;
  localparam logic [11:0] REG_ERROR      = 12'h030;
  localparam logic [11:0] REG_BUF_INDEX  = 12'h034;
  localparam logic [11:0] REG_BUF_DATA   = 12'h038;

  localparam logic [11:0] REG_IV0        = 12'h040;
  localparam logic [11:0] REG_TAG0       = 12'h050;
  localparam logic [11:0] REG_DIN0       = 12'h060;
  localparam logic [11:0] REG_DOUT0      = 12'h070;
  localparam logic [11:0] REG_KEY0       = 12'h080; // write-only, 8 words
  localparam logic [11:0] REG_DIGEST0    = 12'h0A0;

  localparam logic [11:0] REG_PKA_A      = 12'h100; // 8 words, 256-bit
  localparam logic [11:0] REG_PKA_B      = 12'h120;
  localparam logic [11:0] REG_PKA_N      = 12'h140;
  localparam logic [11:0] REG_PKA_R      = 12'h160;

  localparam logic [31:0] ENGINE_VERSION = 32'h0001_0000;

  localparam logic [3:0] OP_AES     = 4'd0;
  localparam logic [3:0] OP_SHA     = 4'd1;
  localparam logic [3:0] OP_PKA     = 4'd2;
  localparam logic [3:0] OP_TRNG    = 4'd3;
  localparam logic [3:0] OP_KEYMGMT = 4'd4;

  localparam logic [1:0] AES_ECB = 2'd0;
  localparam logic [1:0] AES_CBC = 2'd1;
  localparam logic [1:0] AES_CTR = 2'd2;
  localparam logic [1:0] AES_GCM = 2'd3;

  localparam logic [3:0] PKA_MODMUL = 4'd0;
  localparam logic [3:0] PKA_MODEXP = 4'd1;
  localparam logic [3:0] PKA_MODADD = 4'd2;
  localparam logic [3:0] PKA_MODINV = 4'd3;

  localparam int unsigned DMA_MAX_BYTES = 4096;

  function automatic [127:0] le_words_to_block(
      input [31:0] w0, input [31:0] w1, input [31:0] w2, input [31:0] w3);
    le_words_to_block = {
      w0[7:0],  w0[15:8],  w0[23:16],  w0[31:24],
      w1[7:0],  w1[15:8],  w1[23:16],  w1[31:24],
      w2[7:0],  w2[15:8],  w2[23:16],  w2[31:24],
      w3[7:0],  w3[15:8],  w3[23:16],  w3[31:24]
    };
  endfunction

  function automatic [31:0] block_word_le(input [127:0] blk, input [1:0] idx);
    logic [31:0] be;
    unique case (idx)
      2'd0: be = blk[127:96];
      2'd1: be = blk[95:64];
      2'd2: be = blk[63:32];
      default: be = blk[31:0];
    endcase
    block_word_le = {be[7:0], be[15:8], be[23:16], be[31:24]};
  endfunction

  function automatic [255:0] le_words_to_256(input [31:0] w[8]);
    integer i;
    le_words_to_256 = 256'd0;
    for (i = 0; i < 8; i = i + 1) begin
      le_words_to_256[i*32 +: 32] = w[i];
    end
  endfunction
endpackage
