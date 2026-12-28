`timescale 1ns / 1ps

// SoC crypto engine: AXI-Lite control, AES/SHA/PKA, key store, TRNG, AXI DMA.
module crypto_engine (
    input  logic        s_axi_aclk,
    input  logic        s_axi_aresetn,

    input  logic [11:0] s_axi_awaddr,
    input  logic        s_axi_awvalid,
    output logic        s_axi_awready,
    input  logic [31:0] s_axi_wdata,
    input  logic [3:0]  s_axi_wstrb,
    input  logic        s_axi_wvalid,
    output logic        s_axi_wready,
    output logic [1:0]  s_axi_bresp,
    output logic        s_axi_bvalid,
    input  logic        s_axi_bready,
    input  logic [11:0] s_axi_araddr,
    input  logic        s_axi_arvalid,
    output logic        s_axi_arready,
    output logic [31:0] s_axi_rdata,
    output logic [1:0]  s_axi_rresp,
    output logic        s_axi_rvalid,
    input  logic        s_axi_rready,

    output logic [31:0] m_axi_awaddr,
    output logic [7:0]  m_axi_awlen,
    output logic [2:0]  m_axi_awsize,
    output logic [1:0]  m_axi_awburst,
    output logic        m_axi_awvalid,
    input  logic        m_axi_awready,
    output logic [31:0] m_axi_wdata,
    output logic [3:0]  m_axi_wstrb,
    output logic        m_axi_wlast,
    output logic        m_axi_wvalid,
    input  logic        m_axi_wready,
    input  logic [1:0]  m_axi_bresp,
    input  logic        m_axi_bvalid,
    output logic        m_axi_bready,
    output logic [31:0] m_axi_araddr,
    output logic [7:0]  m_axi_arlen,
    output logic [2:0]  m_axi_arsize,
    output logic [1:0]  m_axi_arburst,
    output logic        m_axi_arvalid,
    input  logic        m_axi_arready,
    input  logic [31:0] m_axi_rdata,
    input  logic [1:0]  m_axi_rresp,
    input  logic        m_axi_rlast,
    input  logic        m_axi_rvalid,
    output logic        m_axi_rready,

    input  logic        tamper,
    output logic        irq
);
  import crypto_pkg::*;

  logic clk, rst, rst_n;
  assign clk   = s_axi_aclk;
  assign rst_n = s_axi_aresetn;
  assign rst   = ~s_axi_aresetn;

  // -------------------------------------------------------------------------
  // Registers
  // -------------------------------------------------------------------------
  logic [31:0] reg_ctrl, reg_config, reg_key_slot, reg_length, reg_src, reg_dst;
  logic [31:0] reg_aad_len, reg_error, reg_buf_index;
  logic [31:0] iv[4], tag[4], din[4], dout[4], keyw[8], digestw[8];
  logic [31:0] pka_a[8], pka_b[8], pka_n[8], pka_r[8];
  logic        irq_en, done_flag, busy_flag, error_flag, tag_ok;
  logic [31:0] status_w;

  logic        ibuf_we, obuf_we;
  logic [9:0]  ibuf_waddr, ibuf_raddr, obuf_waddr, obuf_raddr;
  logic [31:0] ibuf_wdata, ibuf_rdata, obuf_wdata, obuf_rdata;
  logic [31:0] win[16];
  logic [12:0] fetch_base;
  logic [4:0]  fetch_nw, fetch_i;
  logic [2:0]  store_i;
  logic [1:0]  pio_i;

  typedef enum logic [5:0] {
    J_IDLE, J_DMA_RD, J_DMA_RD_WAIT,
    J_PIO_COPY, J_FETCH, J_STORE, J_AES_NEXT,
    J_AES_SETUP, J_AES_BLOCK, J_AES_WAIT, J_AES_STORE,
    J_GCM_H, J_GCM_H_WAIT, J_GCM_AAD, J_GCM_AAD_HASH, J_GCM_AAD_WAIT,
    J_GCM_PAY, J_GCM_AES, J_GCM_AES_WAIT, J_GCM_XOR, J_GCM_HASH, J_GCM_HASH_WAIT, J_GCM_NEXT,
    J_GCM_LEN, J_GCM_LEN_WAIT, J_GCM_TAG, J_GCM_TAG_WAIT,
    J_SHA_INIT, J_SHA_BLOCK, J_SHA_WAIT, J_SHA_PAD, J_SHA_PAD2,
    J_PKA, J_PKA_WAIT, J_TRNG, J_KEY, J_DMA_WR, J_DMA_WR_WAIT, J_FINISH
  } job_t;
  job_t job;
  job_t job_ret;

  logic [3:0]  op_r;
  logic        dma_en_r, dec_r, k256_r, use_slot_r;
  logic [1:0]  mode_r;
  logic [12:0] len_r, aad_r, pay_off, cursor;
  logic [127:0] iv_r, ctr_r, j0_r, tag_r, blk, ct_blk, pt_blk;
  logic [12:0] blk_len;
  logic        gcm_decrypt;
  logic [31:0] sha_bytes;
  logic        sha_need_extra;
  integer i;

  // AXI-Lite handshake
  logic        aw_hs, w_hs, ar_hs;
  logic [11:0] awaddr_r, araddr_r;
  logic        aw_hold, w_hold;
  logic [31:0] wdata_r;

  assign aw_hs = s_axi_awvalid && s_axi_awready;
  assign w_hs  = s_axi_wvalid && s_axi_wready;
  assign ar_hs = s_axi_arvalid && s_axi_arready;
  assign s_axi_bresp = 2'b00;
  assign s_axi_rresp = 2'b00;

  // -------------------------------------------------------------------------
  // Sub-engines
  // -------------------------------------------------------------------------
  logic         aes_start, aes_decrypt, aes_k256, aes_busy, aes_done;
  logic [255:0] aes_key;
  logic [127:0] aes_in, aes_out;

  aes_core u_aes (
      .clk(clk), .rst(rst), .start(aes_start), .decrypt(aes_decrypt),
      .key_256(aes_k256), .key(aes_key), .block_in(aes_in),
      .block_out(aes_out), .busy(aes_busy), .done(aes_done)
  );

  logic         sha_init, sha_start, sha_busy, sha_done;
  logic [511:0] sha_block;
  logic [255:0] sha_digest;

  sha256_core u_sha (
      .clk(clk), .rst(rst), .init(sha_init), .start(sha_start),
      .block(sha_block), .digest(sha_digest), .busy(sha_busy), .done(sha_done)
  );

  logic         ghash_start, ghash_busy, ghash_done;
  logic [127:0] ghash_h, ghash_x, ghash_yin, ghash_yout;

  ghash_core u_ghash (
      .clk(clk), .rst(rst), .start(ghash_start), .h(ghash_h),
      .x(ghash_x), .y_in(ghash_yin), .y_out(ghash_yout),
      .busy(ghash_busy), .done(ghash_done)
  );

  logic         pka_start, pka_busy, pka_done, pka_error;
  logic [3:0]   pka_op;
  logic [255:0] pka_ain, pka_bin, pka_nin, pka_rout;

  pka_core u_pka (
      .clk(clk), .rst(rst), .start(pka_start), .opcode(pka_op),
      .a(pka_ain), .b(pka_bin), .n(pka_nin), .r(pka_rout),
      .busy(pka_busy), .done(pka_done), .error(pka_error)
  );

  logic         ks_load, ks_zero_slot, ks_zero_all, ks_from_efuse, ks_valid;
  logic [2:0]   ks_slot;
  logic [255:0] ks_key_in, ks_key_out, ks_kek;
  logic [31:0]  ks_devid;

  key_store u_ks (
      .clk(clk), .rst(rst), .tamper(tamper),
      .load_slot(ks_load), .zeroize_slot(ks_zero_slot), .zeroize_all(ks_zero_all),
      .load_from_efuse(ks_from_efuse), .slot(ks_slot), .key_in(ks_key_in),
      .key_out(ks_key_out), .slot_valid(ks_valid), .kek(ks_kek), .device_id(ks_devid)
  );

  logic        trng_read, trng_valid, trng_health;
  logic [31:0] trng_data;

  trng u_trng (
      .clk(clk), .rst(rst), .read_pulse(trng_read),
      .data(trng_data), .valid(trng_valid), .health_fail(trng_health)
  );

  logic        dma_start_rd, dma_start_wr, dma_busy, dma_done, dma_error;
  logic [31:0] dma_addr;
  logic [12:0] dma_nbytes;
  logic        dma_we;
  logic [9:0]  dma_waddr, dma_raddr;
  logic [31:0] dma_wdata, dma_rdata;
  logic        dma_use_obuf;

  async_ram_1kx32 u_ibuf (
      .clk(clk), .we(ibuf_we), .waddr(ibuf_waddr), .wdata(ibuf_wdata),
      .raddr(ibuf_raddr), .rdata(ibuf_rdata)
  );
  async_ram_1kx32 u_obuf (
      .clk(clk), .we(obuf_we), .waddr(obuf_waddr), .wdata(obuf_wdata),
      .raddr(obuf_raddr), .rdata(obuf_rdata)
  );

  assign dma_rdata = obuf_rdata;

  always_comb begin
    ibuf_we    = 1'b0;
    ibuf_waddr = 10'd0;
    ibuf_wdata = 32'd0;
    if (dma_we) begin
      ibuf_we    = 1'b1;
      ibuf_waddr = dma_waddr;
      ibuf_wdata = dma_wdata;
    end else if (aw_hold && w_hold && !s_axi_bvalid && awaddr_r == REG_BUF_DATA) begin
      ibuf_we    = 1'b1;
      ibuf_waddr = reg_buf_index[11:2];
      ibuf_wdata = wdata_r;
    end else if (job == J_PIO_COPY) begin
      ibuf_we    = 1'b1;
      ibuf_waddr = {8'd0, pio_i};
      unique case (pio_i)
        2'd0: ibuf_wdata = din[0];
        2'd1: ibuf_wdata = din[1];
        2'd2: ibuf_wdata = din[2];
        default: ibuf_wdata = din[3];
      endcase
    end

    if (busy_flag)
      ibuf_raddr = fetch_base[11:2] + {5'd0, fetch_i};
    else
      ibuf_raddr = reg_buf_index[11:2];

    obuf_we    = (job == J_STORE);
    obuf_waddr = cursor[11:2] + {8'd0, store_i[1:0]};
    unique case (store_i[1:0])
      2'd0: obuf_wdata = block_word_le(ct_blk, 2'd0);
      2'd1: obuf_wdata = block_word_le(ct_blk, 2'd1);
      2'd2: obuf_wdata = block_word_le(ct_blk, 2'd2);
      default: obuf_wdata = block_word_le(ct_blk, 2'd3);
    endcase
    obuf_raddr = dma_use_obuf ? dma_raddr : 10'd0;
  end

  axi_dma_master u_dma (
      .clk(clk), .rst_n(rst_n),
      .start_rd(dma_start_rd), .start_wr(dma_start_wr),
      .addr(dma_addr), .nbytes(dma_nbytes),
      .busy(dma_busy), .done(dma_done), .error(dma_error),
      .buf_we(dma_we), .buf_waddr(dma_waddr), .buf_wdata(dma_wdata),
      .buf_raddr(dma_raddr), .buf_rdata(dma_rdata),
      .m_axi_awaddr(m_axi_awaddr), .m_axi_awlen(m_axi_awlen),
      .m_axi_awsize(m_axi_awsize), .m_axi_awburst(m_axi_awburst),
      .m_axi_awvalid(m_axi_awvalid), .m_axi_awready(m_axi_awready),
      .m_axi_wdata(m_axi_wdata), .m_axi_wstrb(m_axi_wstrb),
      .m_axi_wlast(m_axi_wlast), .m_axi_wvalid(m_axi_wvalid),
      .m_axi_wready(m_axi_wready), .m_axi_bresp(m_axi_bresp),
      .m_axi_bvalid(m_axi_bvalid), .m_axi_bready(m_axi_bready),
      .m_axi_araddr(m_axi_araddr), .m_axi_arlen(m_axi_arlen),
      .m_axi_arsize(m_axi_arsize), .m_axi_arburst(m_axi_arburst),
      .m_axi_arvalid(m_axi_arvalid), .m_axi_arready(m_axi_arready),
      .m_axi_rdata(m_axi_rdata), .m_axi_rresp(m_axi_rresp),
      .m_axi_rlast(m_axi_rlast), .m_axi_rvalid(m_axi_rvalid),
      .m_axi_rready(m_axi_rready)
  );

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------
  function automatic [7:0] win_byte(input [5:0] idx);
    logic [31:0] w;
    w = win[idx[5:2]];
    unique case (idx[1:0])
      2'd0: win_byte = w[7:0];
      2'd1: win_byte = w[15:8];
      2'd2: win_byte = w[23:16];
      default: win_byte = w[31:24];
    endcase
  endfunction

  function automatic [127:0] load_wblock(input [12:0] avail);
    integer i;
    logic [7:0] b;
    load_wblock = 128'd0;
    for (i = 0; i < 16; i = i + 1) begin
      if (i < avail)
        b = win_byte(i[5:0]);
      else
        b = 8'd0;
      load_wblock[127 - i*8 -: 8] = b;
    end
  endfunction

  function automatic [31:0] pack_le4(input [7:0] b0, b1, b2, b3);
    pack_le4 = {b3, b2, b1, b0};
  endfunction

  function automatic [255:0] key_from_regs();
    key_from_regs = {
      le_words_to_block(keyw[0], keyw[1], keyw[2], keyw[3]),
      le_words_to_block(keyw[4], keyw[5], keyw[6], keyw[7])
    };
  endfunction

  function automatic [255:0] select_aes_key(input logic slot, input logic k256);
    logic [255:0] raw;
    raw = slot ? ks_key_out : key_from_regs();
    if (k256)
      select_aes_key = raw;
    else
      select_aes_key = {128'd0, raw[255:128]};
  endfunction

  function automatic [255:0] words_to_pka(input logic [31:0] w[8]);
    words_to_pka = {w[7], w[6], w[5], w[4], w[3], w[2], w[1], w[0]};
  endfunction

  // -------------------------------------------------------------------------
  // Job FSM
  // -------------------------------------------------------------------------
  assign irq = irq_en && done_flag;
  assign ks_slot = reg_key_slot[2:0];

  always_comb begin
    status_w = 32'd0;
    status_w[0] = busy_flag;
    status_w[1] = done_flag;
    status_w[2] = error_flag;
    status_w[3] = tag_ok;
    status_w[4] = ks_valid;
    status_w[5] = trng_valid;
    status_w[6] = trng_health;
  end

  // AXI-Lite ready
  always_ff @(posedge clk) begin
    if (rst) begin
      s_axi_awready <= 1'b0;
      s_axi_wready  <= 1'b0;
      s_axi_bvalid  <= 1'b0;
      s_axi_arready <= 1'b0;
      s_axi_rvalid  <= 1'b0;
      s_axi_rdata   <= 32'd0;
      aw_hold       <= 1'b0;
      w_hold        <= 1'b0;
      awaddr_r      <= 12'd0;
      wdata_r       <= 32'd0;
    end else begin
      s_axi_awready <= 1'b0;
      s_axi_wready  <= 1'b0;
      s_axi_arready <= 1'b0;

      if (!aw_hold && s_axi_awvalid && !s_axi_bvalid) begin
        s_axi_awready <= 1'b1;
        awaddr_r      <= s_axi_awaddr;
        aw_hold       <= 1'b1;
      end
      if (!w_hold && s_axi_wvalid && !s_axi_bvalid) begin
        s_axi_wready <= 1'b1;
        wdata_r      <= s_axi_wdata;
        w_hold       <= 1'b1;
      end
      if (aw_hold && w_hold && !s_axi_bvalid) begin
        s_axi_bvalid <= 1'b1;
        aw_hold      <= 1'b0;
        w_hold       <= 1'b0;
      end
      if (s_axi_bvalid && s_axi_bready)
        s_axi_bvalid <= 1'b0;

      if (!s_axi_rvalid && s_axi_arvalid) begin
        s_axi_arready <= 1'b1;
        s_axi_rvalid  <= 1'b1;
        unique case (s_axi_araddr)
          REG_CTRL:      s_axi_rdata <= {reg_ctrl[31:1], 1'b0};
          REG_STATUS:    s_axi_rdata <= status_w;
          REG_IRQ:       s_axi_rdata <= {30'd0, error_flag, done_flag};
          REG_CONFIG:    s_axi_rdata <= reg_config;
          REG_KEY_SLOT:  s_axi_rdata <= reg_key_slot;
          REG_LENGTH:    s_axi_rdata <= reg_length;
          REG_SRC_ADDR:  s_axi_rdata <= reg_src;
          REG_DST_ADDR:  s_axi_rdata <= reg_dst;
          REG_AAD_LEN:   s_axi_rdata <= reg_aad_len;
          REG_TRNG_DATA: s_axi_rdata <= trng_data;
          REG_VERSION:   s_axi_rdata <= ENGINE_VERSION;
          REG_ERROR:     s_axi_rdata <= reg_error;
          REG_BUF_INDEX: s_axi_rdata <= reg_buf_index;
          REG_BUF_DATA:  s_axi_rdata <= ibuf_rdata;
          REG_IV0:       s_axi_rdata <= iv[0];
          REG_IV0+12'h4: s_axi_rdata <= iv[1];
          REG_IV0+12'h8: s_axi_rdata <= iv[2];
          REG_IV0+12'hC: s_axi_rdata <= iv[3];
          REG_TAG0:      s_axi_rdata <= tag[0];
          REG_TAG0+12'h4:s_axi_rdata <= tag[1];
          REG_TAG0+12'h8:s_axi_rdata <= tag[2];
          REG_TAG0+12'hC:s_axi_rdata <= tag[3];
          REG_DIN0:      s_axi_rdata <= din[0];
          REG_DIN0+12'h4:s_axi_rdata <= din[1];
          REG_DIN0+12'h8:s_axi_rdata <= din[2];
          REG_DIN0+12'hC:s_axi_rdata <= din[3];
          REG_DOUT0:     s_axi_rdata <= dout[0];
          REG_DOUT0+12'h4:s_axi_rdata <= dout[1];
          REG_DOUT0+12'h8:s_axi_rdata <= dout[2];
          REG_DOUT0+12'hC:s_axi_rdata <= dout[3];
          REG_DIGEST0:   s_axi_rdata <= digestw[0];
          REG_DIGEST0+12'h4: s_axi_rdata <= digestw[1];
          REG_DIGEST0+12'h8: s_axi_rdata <= digestw[2];
          REG_DIGEST0+12'hC: s_axi_rdata <= digestw[3];
          REG_DIGEST0+12'h10:s_axi_rdata <= digestw[4];
          REG_DIGEST0+12'h14:s_axi_rdata <= digestw[5];
          REG_DIGEST0+12'h18:s_axi_rdata <= digestw[6];
          REG_DIGEST0+12'h1C:s_axi_rdata <= digestw[7];
          REG_PKA_A:     s_axi_rdata <= pka_a[0];
          REG_PKA_A+12'h04: s_axi_rdata <= pka_a[1];
          REG_PKA_A+12'h08: s_axi_rdata <= pka_a[2];
          REG_PKA_A+12'h0C: s_axi_rdata <= pka_a[3];
          REG_PKA_A+12'h10: s_axi_rdata <= pka_a[4];
          REG_PKA_A+12'h14: s_axi_rdata <= pka_a[5];
          REG_PKA_A+12'h18: s_axi_rdata <= pka_a[6];
          REG_PKA_A+12'h1C: s_axi_rdata <= pka_a[7];
          REG_PKA_B:     s_axi_rdata <= pka_b[0];
          REG_PKA_B+12'h04: s_axi_rdata <= pka_b[1];
          REG_PKA_B+12'h08: s_axi_rdata <= pka_b[2];
          REG_PKA_B+12'h0C: s_axi_rdata <= pka_b[3];
          REG_PKA_B+12'h10: s_axi_rdata <= pka_b[4];
          REG_PKA_B+12'h14: s_axi_rdata <= pka_b[5];
          REG_PKA_B+12'h18: s_axi_rdata <= pka_b[6];
          REG_PKA_B+12'h1C: s_axi_rdata <= pka_b[7];
          REG_PKA_N:     s_axi_rdata <= pka_n[0];
          REG_PKA_N+12'h04: s_axi_rdata <= pka_n[1];
          REG_PKA_N+12'h08: s_axi_rdata <= pka_n[2];
          REG_PKA_N+12'h0C: s_axi_rdata <= pka_n[3];
          REG_PKA_N+12'h10: s_axi_rdata <= pka_n[4];
          REG_PKA_N+12'h14: s_axi_rdata <= pka_n[5];
          REG_PKA_N+12'h18: s_axi_rdata <= pka_n[6];
          REG_PKA_N+12'h1C: s_axi_rdata <= pka_n[7];
          REG_PKA_R:     s_axi_rdata <= pka_r[0];
          REG_PKA_R+12'h04: s_axi_rdata <= pka_r[1];
          REG_PKA_R+12'h08: s_axi_rdata <= pka_r[2];
          REG_PKA_R+12'h0C: s_axi_rdata <= pka_r[3];
          REG_PKA_R+12'h10: s_axi_rdata <= pka_r[4];
          REG_PKA_R+12'h14: s_axi_rdata <= pka_r[5];
          REG_PKA_R+12'h18: s_axi_rdata <= pka_r[6];
          REG_PKA_R+12'h1C: s_axi_rdata <= pka_r[7];
          default:       s_axi_rdata <= 32'd0; // keys are write-only
        endcase
      end
      if (s_axi_rvalid && s_axi_rready)
        s_axi_rvalid <= 1'b0;
    end
  end

  // Register writes + job engine
  always_ff @(posedge clk) begin
    if (rst) begin
      reg_ctrl      <= 32'd0;
      reg_config    <= 32'd0;
      reg_key_slot  <= 32'd0;
      reg_length    <= 32'd0;
      reg_src       <= 32'd0;
      reg_dst       <= 32'd0;
      reg_aad_len   <= 32'd0;
      reg_error     <= 32'd0;
      reg_buf_index <= 32'd0;
      irq_en        <= 1'b0;
      done_flag     <= 1'b0;
      busy_flag     <= 1'b0;
      error_flag    <= 1'b0;
      tag_ok        <= 1'b0;
      job           <= J_IDLE;
      aes_start     <= 1'b0;
      sha_init      <= 1'b0;
      sha_start     <= 1'b0;
      ghash_start   <= 1'b0;
      pka_start     <= 1'b0;
      ks_load       <= 1'b0;
      ks_zero_slot  <= 1'b0;
      ks_zero_all   <= 1'b0;
      ks_from_efuse <= 1'b0;
      trng_read     <= 1'b0;
      dma_start_rd  <= 1'b0;
      dma_start_wr  <= 1'b0;
      dma_use_obuf  <= 1'b0;
      fetch_nw      <= 5'd0;
      fetch_i       <= 5'd0;
      store_i       <= 3'd0;
      pio_i         <= 2'd0;
      job_ret       <= J_IDLE;
      fetch_base    <= 13'd0;
      for (i = 0; i < 4; i = i + 1) begin
        iv[i] <= 32'd0; tag[i] <= 32'd0; din[i] <= 32'd0; dout[i] <= 32'd0;
      end
      for (i = 0; i < 8; i = i + 1) begin
        keyw[i] <= 32'd0; digestw[i] <= 32'd0;
        pka_a[i] <= 32'd0; pka_b[i] <= 32'd0; pka_n[i] <= 32'd0; pka_r[i] <= 32'd0;
      end
    end else begin
      aes_start    <= 1'b0;
      sha_init     <= 1'b0;
      sha_start    <= 1'b0;
      ghash_start  <= 1'b0;
      pka_start    <= 1'b0;
      ks_load      <= 1'b0;
      ks_zero_slot <= 1'b0;
      ks_zero_all  <= 1'b0;
      trng_read    <= 1'b0;
      dma_start_rd <= 1'b0;
      dma_start_wr <= 1'b0;

      // AXI write commit
      if (aw_hold && w_hold && !s_axi_bvalid) begin
        unique case (awaddr_r)
          REG_CTRL: begin
            reg_ctrl <= wdata_r;
            irq_en   <= wdata_r[1];
            if (wdata_r[0] && !busy_flag) begin
              busy_flag  <= 1'b1;
              done_flag  <= 1'b0;
              error_flag <= 1'b0;
              tag_ok     <= 1'b0;
              reg_error  <= 32'd0;
              op_r       <= wdata_r[7:4];
              dma_en_r   <= wdata_r[2];
              mode_r     <= reg_config[1:0];
              dec_r      <= reg_config[2];
              k256_r     <= reg_config[3];
              use_slot_r <= reg_config[4];
              pka_op     <= reg_config[11:8];
              len_r      <= (wdata_r[7:4] == OP_AES && reg_length[12:0] == 13'd0) ? 13'd16 : reg_length[12:0];
              aad_r      <= reg_aad_len[12:0];
              job        <= J_IDLE; // start below
            end
          end
          REG_IRQ: begin
            if (wdata_r[0]) done_flag  <= 1'b0;
            if (wdata_r[1]) error_flag <= 1'b0;
          end
          REG_CONFIG:    reg_config    <= wdata_r;
          REG_KEY_SLOT:  reg_key_slot  <= wdata_r;
          REG_KEY_CTRL: begin
            ks_from_efuse <= wdata_r[1];
            ks_key_in     <= use_slot_r ? ks_key_out : key_from_regs();
            if (wdata_r[0] || wdata_r[1]) ks_load <= 1'b1;
            if (wdata_r[2]) ks_zero_slot <= 1'b1;
            if (wdata_r[3]) ks_zero_all  <= 1'b1;
          end
          REG_LENGTH:    reg_length    <= wdata_r;
          REG_SRC_ADDR:  reg_src       <= wdata_r;
          REG_DST_ADDR:  reg_dst       <= wdata_r;
          REG_AAD_LEN:   reg_aad_len   <= wdata_r;
          REG_BUF_INDEX: reg_buf_index <= wdata_r;
          REG_BUF_DATA: begin
            reg_buf_index <= reg_buf_index + 32'd4;
          end
          REG_IV0:       iv[0] <= wdata_r;
          REG_IV0+12'h4: iv[1] <= wdata_r;
          REG_IV0+12'h8: iv[2] <= wdata_r;
          REG_IV0+12'hC: iv[3] <= wdata_r;
          REG_TAG0:      tag[0] <= wdata_r;
          REG_TAG0+12'h4:tag[1] <= wdata_r;
          REG_TAG0+12'h8:tag[2] <= wdata_r;
          REG_TAG0+12'hC:tag[3] <= wdata_r;
          REG_DIN0:      din[0] <= wdata_r;
          REG_DIN0+12'h4:din[1] <= wdata_r;
          REG_DIN0+12'h8:din[2] <= wdata_r;
          REG_DIN0+12'hC:din[3] <= wdata_r;
          REG_KEY0:      keyw[0] <= wdata_r;
          REG_KEY0+12'h04: keyw[1] <= wdata_r;
          REG_KEY0+12'h08: keyw[2] <= wdata_r;
          REG_KEY0+12'h0C: keyw[3] <= wdata_r;
          REG_KEY0+12'h10: keyw[4] <= wdata_r;
          REG_KEY0+12'h14: keyw[5] <= wdata_r;
          REG_KEY0+12'h18: keyw[6] <= wdata_r;
          REG_KEY0+12'h1C: keyw[7] <= wdata_r;
          REG_PKA_A:     pka_a[0] <= wdata_r;
          REG_PKA_A+12'h04: pka_a[1] <= wdata_r;
          REG_PKA_A+12'h08: pka_a[2] <= wdata_r;
          REG_PKA_A+12'h0C: pka_a[3] <= wdata_r;
          REG_PKA_A+12'h10: pka_a[4] <= wdata_r;
          REG_PKA_A+12'h14: pka_a[5] <= wdata_r;
          REG_PKA_A+12'h18: pka_a[6] <= wdata_r;
          REG_PKA_A+12'h1C: pka_a[7] <= wdata_r;
          REG_PKA_B:     pka_b[0] <= wdata_r;
          REG_PKA_B+12'h04: pka_b[1] <= wdata_r;
          REG_PKA_B+12'h08: pka_b[2] <= wdata_r;
          REG_PKA_B+12'h0C: pka_b[3] <= wdata_r;
          REG_PKA_B+12'h10: pka_b[4] <= wdata_r;
          REG_PKA_B+12'h14: pka_b[5] <= wdata_r;
          REG_PKA_B+12'h18: pka_b[6] <= wdata_r;
          REG_PKA_B+12'h1C: pka_b[7] <= wdata_r;
          REG_PKA_N:     pka_n[0] <= wdata_r;
          REG_PKA_N+12'h04: pka_n[1] <= wdata_r;
          REG_PKA_N+12'h08: pka_n[2] <= wdata_r;
          REG_PKA_N+12'h0C: pka_n[3] <= wdata_r;
          REG_PKA_N+12'h10: pka_n[4] <= wdata_r;
          REG_PKA_N+12'h14: pka_n[5] <= wdata_r;
          REG_PKA_N+12'h18: pka_n[6] <= wdata_r;
          REG_PKA_N+12'h1C: pka_n[7] <= wdata_r;
          default: ;
        endcase
      end

      // Start pulse: CTRL write with START sets busy, launch job next
      if (busy_flag && job == J_IDLE && !done_flag) begin
        if (len_r > DMA_MAX_BYTES[12:0] || aad_r + len_r > DMA_MAX_BYTES[12:0]) begin
          error_flag <= 1'b1;
          reg_error  <= 32'd1;
          job        <= J_FINISH;
        end else if (op_r == OP_AES) begin
          iv_r <= le_words_to_block(iv[0], iv[1], iv[2], iv[3]);
          if (dma_en_r) begin
            dma_addr     <= reg_src;
            dma_nbytes   <= aad_r + len_r;
            dma_start_rd <= 1'b1;
            job          <= J_DMA_RD_WAIT;
          end else begin
            // Single-block PIO uses DIN. Multi-block, GCM, and AAD use the buffer.
            if (len_r <= 13'd16 && aad_r == 13'd0 && mode_r != AES_GCM) begin
              pio_i <= 2'd0;
              job   <= J_PIO_COPY;
            end else begin
              job <= (mode_r == AES_GCM) ? J_GCM_H : J_AES_SETUP;
            end
          end
        end else if (op_r == OP_SHA) begin
          if (dma_en_r) begin
            dma_addr     <= reg_src;
            dma_nbytes   <= len_r;
            dma_start_rd <= 1'b1;
            job          <= J_DMA_RD_WAIT;
          end else begin
            job <= J_SHA_INIT;
          end
        end else if (op_r == OP_PKA) begin
          job <= J_PKA;
        end else if (op_r == OP_TRNG) begin
          job <= J_TRNG;
        end else if (op_r == OP_KEYMGMT) begin
          job <= J_KEY;
        end else begin
          error_flag <= 1'b1;
          reg_error  <= 32'd5;
          job        <= J_FINISH;
        end
      end

      unique case (job)
        J_IDLE: begin
        end

        J_PIO_COPY: begin
          if (pio_i == 2'd3)
            job <= (mode_r == AES_GCM) ? J_GCM_H : J_AES_SETUP;
          else
            pio_i <= pio_i + 2'd1;
        end

        J_FETCH: begin
          win[fetch_i] <= ibuf_rdata;
          if (fetch_i + 5'd1 >= fetch_nw)
            job <= job_ret;
          else
            fetch_i <= fetch_i + 5'd1;
        end

        J_STORE: begin
          if (store_i == 3'd3)
            job <= job_ret;
          else
            store_i <= store_i + 3'd1;
        end

        J_AES_NEXT: begin
          cursor <= cursor + 13'd16;
          job    <= J_AES_BLOCK;
        end

        J_DMA_RD_WAIT: begin
          if (dma_done) begin
            if (dma_error) begin
              error_flag <= 1'b1;
              reg_error  <= 32'd2;
              job        <= J_FINISH;
            end else if (op_r == OP_SHA) begin
              job <= J_SHA_INIT;
            end else begin
              job <= (mode_r == AES_GCM) ? J_GCM_H : J_AES_SETUP;
            end
          end
        end

        J_AES_SETUP: begin
          cursor   <= 13'd0;
          pay_off  <= 13'd0;
          ctr_r    <= iv_r;
          fetch_nw <= 5'd0;
          job      <= J_AES_BLOCK;
        end

        J_AES_BLOCK: begin
          if (cursor >= len_r) begin
            dout[0] <= block_word_le(ct_blk, 2'd0);
            dout[1] <= block_word_le(ct_blk, 2'd1);
            dout[2] <= block_word_le(ct_blk, 2'd2);
            dout[3] <= block_word_le(ct_blk, 2'd3);
            if (dma_en_r) begin
              dma_addr     <= reg_dst;
              dma_nbytes   <= len_r;
              dma_use_obuf <= 1'b1;
              dma_start_wr <= 1'b1;
              job          <= J_DMA_WR_WAIT;
            end else begin
              job <= J_FINISH;
            end
          end else if (fetch_nw == 5'd0) begin
            fetch_base <= cursor;
            fetch_nw   <= 5'd4;
            fetch_i    <= 5'd0;
            job_ret    <= J_AES_BLOCK;
            job        <= J_FETCH;
          end else begin
            fetch_nw <= 5'd0;
            blk_len = (len_r - cursor > 13'd16) ? 13'd16 : (len_r - cursor);
            blk     = load_wblock(blk_len);
            if (mode_r == AES_CBC && !dec_r)
              aes_in <= blk ^ iv_r;
            else if (mode_r == AES_CTR)
              aes_in <= ctr_r;
            else
              aes_in <= blk;
            aes_key     <= select_aes_key(use_slot_r, k256_r);
            aes_k256    <= k256_r;
            aes_decrypt <= (mode_r == AES_CTR) ? 1'b0 : dec_r;
            aes_start   <= 1'b1;
            job         <= J_AES_WAIT;
          end
        end

        J_AES_WAIT: begin
          if (aes_done) begin
            if (mode_r == AES_CTR)
              ct_blk = aes_out ^ blk;
            else if (mode_r == AES_CBC && dec_r)
              ct_blk = aes_out ^ iv_r;
            else
              ct_blk = aes_out;
            job <= J_AES_STORE;
          end
        end

        J_AES_STORE: begin
          if (mode_r == AES_CBC)
            iv_r <= dec_r ? blk : ct_blk;
          if (mode_r == AES_CTR)
            ctr_r <= {ctr_r[127:32], ctr_r[31:0] + 32'd1};
          store_i  <= 3'd0;
          job_ret  <= J_AES_NEXT;
          fetch_nw <= 5'd0;
          job      <= J_STORE;
        end

        // ---------------- GCM ----------------
        J_GCM_H: begin
          aes_in      <= 128'd0;
          aes_key     <= select_aes_key(use_slot_r, k256_r);
          aes_k256    <= k256_r;
          aes_decrypt <= 1'b0;
          aes_start   <= 1'b1;
          job         <= J_GCM_H_WAIT;
        end

        J_GCM_H_WAIT: begin
          if (aes_done) begin
            ghash_h     <= aes_out;
            ghash_yin   <= 128'd0;
            j0_r        <= {iv_r[127:32], 32'h00000001};
            ctr_r       <= {iv_r[127:32], 32'h00000002};
            cursor      <= 13'd0;
            pay_off     <= aad_r;
            gcm_decrypt <= dec_r;
            fetch_nw    <= 5'd0;
            job         <= J_GCM_AAD;
          end
        end

        J_GCM_AAD: begin
          if (cursor >= aad_r) begin
            cursor <= 13'd0;
            job    <= J_GCM_PAY;
          end else if (fetch_nw == 5'd0) begin
            fetch_base <= cursor;
            fetch_nw   <= 5'd4;
            fetch_i    <= 5'd0;
            job_ret    <= J_GCM_AAD;
            job        <= J_FETCH;
          end else begin
            fetch_nw    <= 5'd0;
            blk_len     = (aad_r - cursor > 13'd16) ? 13'd16 : (aad_r - cursor);
            ghash_x     <= load_wblock(blk_len);
            ghash_start <= 1'b1;
            job         <= J_GCM_AAD_WAIT;
          end
        end

        J_GCM_AAD_WAIT: begin
          if (ghash_done) begin
            ghash_yin <= ghash_yout;
            cursor    <= cursor + 13'd16;
            job       <= J_GCM_AAD;
          end
        end

        J_GCM_NEXT: begin
          cursor <= cursor + 13'd16;
          job    <= J_GCM_PAY;
        end

        J_GCM_PAY: begin
          if (cursor >= len_r) begin
            job <= J_GCM_LEN;
          end else begin
            aes_in      <= ctr_r;
            aes_decrypt <= 1'b0;
            aes_start   <= 1'b1;
            job         <= J_GCM_AES_WAIT;
          end
        end

        J_GCM_AES_WAIT: begin
          if (aes_done) begin
            fetch_base <= pay_off + cursor;
            fetch_nw   <= 5'd4;
            fetch_i    <= 5'd0;
            job_ret    <= J_GCM_XOR;
            job        <= J_FETCH;
          end
        end

        J_GCM_XOR: begin
          blk_len = (len_r - cursor > 13'd16) ? 13'd16 : (len_r - cursor);
          blk     = load_wblock(blk_len);
          ct_blk  = aes_out ^ blk;
          for (i = 0; i < 16; i = i + 1) begin
            if (i >= blk_len)
              ct_blk[127 - i*8 -: 8] = 8'd0;
          end
          fetch_nw <= 5'd0;
          job      <= J_GCM_HASH;
        end

        J_GCM_HASH: begin
          // Encrypt: hash ciphertext. Decrypt: hash input ciphertext.
          ghash_x     <= gcm_decrypt ? blk : ct_blk;
          ghash_start <= 1'b1;
          job         <= J_GCM_HASH_WAIT;
        end

        J_GCM_HASH_WAIT: begin
          if (ghash_done) begin
            ghash_yin <= ghash_yout;
            ctr_r     <= {ctr_r[127:32], ctr_r[31:0] + 32'd1};
            store_i   <= 3'd0;
            job_ret   <= J_GCM_NEXT;
            fetch_nw  <= 5'd0;
            job       <= J_STORE;
          end
        end

        J_GCM_LEN: begin
          ghash_x     <= {48'd0, aad_r, 3'b000, 48'd0, len_r, 3'b000};
          ghash_start <= 1'b1;
          job         <= J_GCM_LEN_WAIT;
        end

        J_GCM_LEN_WAIT: begin
          if (ghash_done) begin
            ghash_yin <= ghash_yout;
            aes_in    <= j0_r;
            aes_start <= 1'b1;
            job       <= J_GCM_TAG_WAIT;
          end
        end

        J_GCM_TAG_WAIT: begin
          if (aes_done) begin
            tag_r  = aes_out ^ ghash_yin;
            tag[0] <= block_word_le(tag_r, 2'd0);
            tag[1] <= block_word_le(tag_r, 2'd1);
            tag[2] <= block_word_le(tag_r, 2'd2);
            tag[3] <= block_word_le(tag_r, 2'd3);
            if (gcm_decrypt) begin
              tag_ok <= (tag_r == le_words_to_block(tag[0], tag[1], tag[2], tag[3]));
              if (tag_r != le_words_to_block(tag[0], tag[1], tag[2], tag[3])) begin
                error_flag <= 1'b1;
                reg_error  <= 32'd4;
              end
            end else begin
              tag_ok <= 1'b1;
            end
            dout[0] <= block_word_le(ct_blk, 2'd0);
            dout[1] <= block_word_le(ct_blk, 2'd1);
            dout[2] <= block_word_le(ct_blk, 2'd2);
            dout[3] <= block_word_le(ct_blk, 2'd3);
            if (dma_en_r) begin
              dma_addr     <= reg_dst;
              dma_nbytes   <= len_r;
              dma_use_obuf <= 1'b1;
              dma_start_wr <= 1'b1;
              job          <= J_DMA_WR_WAIT;
            end else begin
              job <= J_FINISH;
            end
          end
        end

        // ---------------- SHA-256 ----------------
        J_SHA_INIT: begin
          sha_init  <= 1'b1;
          cursor    <= 13'd0;
          sha_bytes <= {19'd0, len_r};
          fetch_nw  <= 5'd0;
          job       <= J_SHA_BLOCK;
        end

        J_SHA_BLOCK: begin
          if (cursor + 13'd64 <= len_r) begin
            if (fetch_nw == 5'd0) begin
              fetch_base <= cursor;
              fetch_nw   <= 5'd16;
              fetch_i    <= 5'd0;
              job_ret    <= J_SHA_BLOCK;
              job        <= J_FETCH;
            end else begin
              fetch_nw <= 5'd0;
              for (i = 0; i < 64; i = i + 1)
                sha_block[511 - i*8 -: 8] <= win_byte(i[5:0]);
              sha_start <= 1'b1;
              cursor    <= cursor + 13'd64;
              job       <= J_SHA_WAIT;
            end
          end else begin
            job <= J_SHA_PAD;
          end
        end

        J_SHA_WAIT: begin
          if (sha_done)
            job <= J_SHA_BLOCK;
        end

        J_SHA_PAD: begin
          logic [511:0] pad;
          logic [12:0]  rem;
          if (fetch_nw == 5'd0 && (len_r != cursor)) begin
            fetch_base <= cursor;
            fetch_nw   <= 5'd16;
            fetch_i    <= 5'd0;
            job_ret    <= J_SHA_PAD;
            job        <= J_FETCH;
          end else begin
            pad = 512'd0;
            rem = len_r - cursor;
            fetch_nw <= 5'd0;
            for (i = 0; i < 64; i = i + 1) begin
              if (i < rem)
                pad[511 - i*8 -: 8] = win_byte(i[5:0]);
              else if (i == rem)
                pad[511 - i*8 -: 8] = 8'h80;
            end
            if (rem < 13'd56) begin
              pad[63:0] = {32'd0, sha_bytes} << 3;
              sha_block <= pad;
              sha_start <= 1'b1;
              sha_need_extra <= 1'b0;
              job <= J_SHA_PAD2;
            end else begin
              sha_block <= pad;
              sha_start <= 1'b1;
              sha_need_extra <= 1'b1;
              job <= J_SHA_PAD2;
            end
          end
        end

        J_SHA_PAD2: begin
          if (sha_done) begin
            if (sha_need_extra) begin
              sha_block <= {448'd0, 32'd0, sha_bytes << 3};
              sha_start <= 1'b1;
              sha_need_extra <= 1'b0;
            end else begin
              digestw[0] <= {sha_digest[231:224], sha_digest[239:232], sha_digest[247:240], sha_digest[255:248]};
              digestw[1] <= {sha_digest[199:192], sha_digest[207:200], sha_digest[215:208], sha_digest[223:216]};
              digestw[2] <= {sha_digest[167:160], sha_digest[175:168], sha_digest[183:176], sha_digest[191:184]};
              digestw[3] <= {sha_digest[135:128], sha_digest[143:136], sha_digest[151:144], sha_digest[159:152]};
              digestw[4] <= {sha_digest[103:96],  sha_digest[111:104], sha_digest[119:112], sha_digest[127:120]};
              digestw[5] <= {sha_digest[71:64],   sha_digest[79:72],   sha_digest[87:80],   sha_digest[95:88]};
              digestw[6] <= {sha_digest[39:32],   sha_digest[47:40],   sha_digest[55:48],   sha_digest[63:56]};
              digestw[7] <= {sha_digest[7:0],     sha_digest[15:8],    sha_digest[23:16],   sha_digest[31:24]};
              job <= J_FINISH;
            end
          end
        end

        J_PKA: begin
          pka_ain   <= words_to_pka(pka_a);
          pka_bin   <= words_to_pka(pka_b);
          pka_nin   <= words_to_pka(pka_n);
          pka_start <= 1'b1;
          job       <= J_PKA_WAIT;
        end

        J_PKA_WAIT: begin
          if (pka_done) begin
            pka_r[0] <= pka_rout[31:0];
            pka_r[1] <= pka_rout[63:32];
            pka_r[2] <= pka_rout[95:64];
            pka_r[3] <= pka_rout[127:96];
            pka_r[4] <= pka_rout[159:128];
            pka_r[5] <= pka_rout[191:160];
            pka_r[6] <= pka_rout[223:192];
            pka_r[7] <= pka_rout[255:224];
            if (pka_error) begin
              error_flag <= 1'b1;
              reg_error  <= 32'd3;
            end
            job <= J_FINISH;
          end
        end

        J_TRNG: begin
          if (trng_valid) begin
            trng_read <= 1'b1;
            job       <= J_FINISH;
          end
        end

        J_KEY: begin
          job <= J_FINISH;
        end

        J_DMA_WR_WAIT: begin
          dma_use_obuf <= 1'b1;
          if (dma_done) begin
            dma_use_obuf <= 1'b0;
            if (dma_error) begin
              error_flag <= 1'b1;
              reg_error  <= 32'd2;
            end
            job <= J_FINISH;
          end
        end

        J_FINISH: begin
          busy_flag <= 1'b0;
          done_flag <= 1'b1;
          job       <= J_IDLE;
        end

        default: job <= J_IDLE;
      endcase
    end
  end
endmodule
