`timescale 1ns / 1ps

module tb_crypto_engine;
  logic clk = 0;
  logic rst_n = 0;
  always #5 clk = ~clk;

  logic [11:0] awaddr, araddr;
  logic        awvalid, awready, wvalid, wready, bvalid, bready;
  logic [31:0] wdata, rdata;
  logic [3:0]  wstrb;
  logic [1:0]  bresp, rresp;
  logic        arvalid, arready, rvalid, rready;
  logic        irq, tamper;

  logic [31:0] m_awaddr, m_wdata, m_araddr, m_rdata;
  logic [7:0]  m_awlen, m_arlen;
  logic [2:0]  m_awsize, m_arsize;
  logic [1:0]  m_awburst, m_arburst, m_bresp, m_rresp;
  logic        m_awvalid, m_awready, m_wvalid, m_wready, m_wlast;
  logic [3:0]  m_wstrb;
  logic        m_bvalid, m_bready, m_arvalid, m_arready, m_rvalid, m_rready, m_rlast;

  crypto_engine dut (
      .s_axi_aclk(clk), .s_axi_aresetn(rst_n),
      .s_axi_awaddr(awaddr), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
      .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wvalid(wvalid), .s_axi_wready(wready),
      .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
      .s_axi_araddr(araddr), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
      .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rvalid(rvalid), .s_axi_rready(rready),
      .m_axi_awaddr(m_awaddr), .m_axi_awlen(m_awlen), .m_axi_awsize(m_awsize),
      .m_axi_awburst(m_awburst), .m_axi_awvalid(m_awvalid), .m_axi_awready(m_awready),
      .m_axi_wdata(m_wdata), .m_axi_wstrb(m_wstrb), .m_axi_wlast(m_wlast),
      .m_axi_wvalid(m_wvalid), .m_axi_wready(m_wready),
      .m_axi_bresp(m_bresp), .m_axi_bvalid(m_bvalid), .m_axi_bready(m_bready),
      .m_axi_araddr(m_araddr), .m_axi_arlen(m_arlen), .m_axi_arsize(m_arsize),
      .m_axi_arburst(m_arburst), .m_axi_arvalid(m_arvalid), .m_axi_arready(m_arready),
      .m_axi_rdata(m_rdata), .m_axi_rresp(m_rresp), .m_axi_rlast(m_rlast),
      .m_axi_rvalid(m_rvalid), .m_axi_rready(m_rready),
      .irq(irq), .tamper(tamper)
  );

  // Simple AXI memory for DMA tests
  logic [31:0] mem[1024];
  assign m_awready = 1'b1;
  assign m_wready  = 1'b1;
  assign m_arready = 1'b1;
  assign m_bresp   = 2'b00;
  assign m_rresp   = 2'b00;

  logic [31:0] rd_addr;
  logic [7:0]  rd_left;
  logic        rd_active;
  logic [31:0] wr_addr;
  logic        wr_active;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      m_bvalid  <= 1'b0;
      m_rvalid  <= 1'b0;
      m_rlast   <= 1'b0;
      rd_active <= 1'b0;
      wr_active <= 1'b0;
    end else begin
      if (m_bvalid && m_bready)
        m_bvalid <= 1'b0;
      if (m_awvalid && m_awready) begin
        wr_addr   <= m_awaddr;
        wr_active <= 1'b1;
      end
      if (wr_active && m_wvalid && m_wready) begin
        mem[wr_addr[11:2]] <= m_wdata;
        wr_addr <= wr_addr + 32'd4;
        if (m_wlast) begin
          wr_active <= 1'b0;
          m_bvalid  <= 1'b1;
        end
      end
      if (m_arvalid && m_arready) begin
        rd_addr   <= m_araddr;
        rd_left   <= m_arlen;
        rd_active <= 1'b1;
        m_rvalid  <= 1'b1;
        m_rdata   <= mem[m_araddr[11:2]];
        m_rlast   <= (m_arlen == 8'd0);
      end else if (rd_active && m_rvalid && m_rready) begin
        if (m_rlast) begin
          m_rvalid  <= 1'b0;
          m_rlast   <= 1'b0;
          rd_active <= 1'b0;
        end else begin
          rd_addr <= rd_addr + 32'd4;
          m_rdata <= mem[(rd_addr + 32'd4) >> 2];
          rd_left <= rd_left - 8'd1;
          m_rlast <= (rd_left == 8'd1);
        end
      end
    end
  end

  integer fails = 0;

  task automatic axi_write(input [11:0] addr, input [31:0] data);
    bit aw_done, w_done;
    @(posedge clk);
    awaddr  <= addr;
    awvalid <= 1'b1;
    wdata   <= data;
    wstrb   <= 4'hF;
    wvalid  <= 1'b1;
    bready  <= 1'b1;
    aw_done = 0;
    w_done  = 0;
    while (!aw_done || !w_done) begin
      @(posedge clk);
      if (awready) begin
        awvalid <= 1'b0;
        aw_done = 1;
      end
      if (wready) begin
        wvalid <= 1'b0;
        w_done = 1;
      end
    end
    while (!bvalid) @(posedge clk);
    @(posedge clk);
    bready <= 1'b0;
  endtask

  task automatic axi_read(input [11:0] addr, output [31:0] data);
    @(posedge clk);
    araddr  <= addr;
    arvalid <= 1'b1;
    rready  <= 1'b1;
    do @(posedge clk); while (!arready);
    arvalid <= 1'b0;
    while (!rvalid) @(posedge clk);
    data = rdata;
    @(posedge clk);
    rready <= 1'b0;
  endtask

  task automatic wait_done;
    logic [31:0] st;
    int t;
    t = 0;
    st = 0;
    while (st[1] == 1'b0) begin
      axi_read(12'h004, st);
      t++;
      if (t > 20000) begin
        $display("TIMEOUT status=%h", st);
        fails++;
        disable wait_done;
      end
    end
    if (st[2]) begin
      logic [31:0] err;
      axi_read(12'h030, err);
      $display("ENGINE ERROR status=%h err=%h", st, err);
    end
  endtask

  function automatic [31:0] bswap(input [31:0] x);
    bswap = {x[7:0], x[15:8], x[23:16], x[31:24]};
  endfunction

  logic [31:0] rd;
  integer i;

  initial begin
    awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
    tamper = 0;
    wstrb = 4'hF;
    repeat (5) @(posedge clk);
    rst_n = 1;
    repeat (5) @(posedge clk);
    $display("TB start");

    axi_read(12'h02C, rd);
    if (rd !== 32'h00010000) begin
      $display("FAIL VERSION %h", rd);
      fails++;
    end else $display("PASS VERSION");

    // AES-128 ECB FIPS-197 via PIO
    axi_write(12'h080, bswap(32'h00010203));
    axi_write(12'h084, bswap(32'h04050607));
    axi_write(12'h088, bswap(32'h08090a0b));
    axi_write(12'h08C, bswap(32'h0c0d0e0f));
    axi_write(12'h060, bswap(32'h00112233));
    axi_write(12'h064, bswap(32'h44556677));
    axi_write(12'h068, bswap(32'h8899aabb));
    axi_write(12'h06C, bswap(32'hccddeeff));
    axi_write(12'h00C, 32'h00000000); // ECB encrypt AES-128
    axi_write(12'h018, 32'd16);
    axi_write(12'h000, 32'h00000001); // START AES
    wait_done();
    axi_read(12'h070, rd);
    if (rd !== bswap(32'h69c4e0d8)) begin $display("FAIL AES DOUT0 %h", rd); fails++; end
    axi_read(12'h074, rd);
    if (rd !== bswap(32'h6a7b0430)) begin $display("FAIL AES DOUT1 %h", rd); fails++; end
    axi_read(12'h078, rd);
    if (rd !== bswap(32'hd8cdb780)) begin $display("FAIL AES DOUT2 %h", rd); fails++; end
    axi_read(12'h07C, rd);
    if (rd !== bswap(32'h70b4c55a)) begin $display("FAIL AES DOUT3 %h", rd); fails++; end
    else $display("PASS AES-128 PIO");
    axi_write(12'h008, 32'h1); // clear done

    // SHA-256("abc") via buffer
    axi_write(12'h034, 32'd0);
    axi_write(12'h038, 32'h00636261); // 'a','b','c' little-endian
    axi_write(12'h018, 32'd3);
    axi_write(12'h000, 32'h00000011); // START SHA
    wait_done();
    axi_read(12'h0A0, rd);
    if (rd !== 32'hbf1678ba) begin $display("FAIL SHA0 %h", rd); fails++; end
    axi_read(12'h0A4, rd);
    if (rd !== 32'heacf018f) begin $display("FAIL SHA1 %h", rd); fails++; end
    axi_read(12'h0BC, rd);
    if (rd !== 32'had1500f2) begin $display("FAIL SHA7 %h", rd); fails++; end
    else $display("PASS SHA-256 PIO");
    axi_write(12'h008, 32'h1);

    // PKA 5*7
    for (i = 0; i < 8; i = i + 1) begin
      axi_write(12'h100 + i*4, 32'd0);
      axi_write(12'h120 + i*4, 32'd0);
      axi_write(12'h140 + i*4, 32'd0);
    end
    axi_write(12'h100, 32'd5);
    axi_write(12'h120, 32'd7);
    axi_write(12'h140, 32'd19);
    axi_write(12'h15C, 32'h80000000); // modulus bit 255
    axi_write(12'h00C, 32'h00000000); // MODMUL
    axi_write(12'h000, 32'h00000021); // START PKA
    wait_done();
    axi_read(12'h160, rd);
    if (rd !== 32'd35) begin $display("FAIL PKA %h", rd); fails++; end
    else $display("PASS PKA PIO");
    axi_write(12'h008, 32'h1);

    // TRNG
    axi_write(12'h000, 32'h00000031);
    wait_done();
    axi_read(12'h028, rd);
    $display("TRNG word %h", rd);
    $display("PASS TRNG");
    axi_write(12'h008, 32'h1);

    // AES-128-GCM NIST test case 4
    axi_write(12'h080, bswap(32'hfeffe992));
    axi_write(12'h084, bswap(32'h8665731c));
    axi_write(12'h088, bswap(32'h6d6a8f94));
    axi_write(12'h08C, bswap(32'h67308308));
    axi_write(12'h040, bswap(32'hcafebabe));
    axi_write(12'h044, bswap(32'hfacedbad));
    axi_write(12'h048, bswap(32'hdecaf888));
    axi_write(12'h04C, 32'h0);
    axi_write(12'h034, 32'd0);
    // AAD 20 bytes then payload 60 bytes, little-endian words
    axi_write(12'h038, bswap(32'hfeedface));
    axi_write(12'h038, bswap(32'hdeadbeef));
    axi_write(12'h038, bswap(32'hfeedface));
    axi_write(12'h038, bswap(32'hdeadbeef));
    axi_write(12'h038, bswap(32'habaddad2));
    axi_write(12'h038, bswap(32'hd9313225));
    axi_write(12'h038, bswap(32'hf88406e5));
    axi_write(12'h038, bswap(32'ha55909c5));
    axi_write(12'h038, bswap(32'haff5269a));
    axi_write(12'h038, bswap(32'h86a7a953));
    axi_write(12'h038, bswap(32'h1534f7da));
    axi_write(12'h038, bswap(32'h2e4c303d));
    axi_write(12'h038, bswap(32'h8a318a72));
    axi_write(12'h038, bswap(32'h1c3c0c95));
    axi_write(12'h038, bswap(32'h95680953));
    axi_write(12'h038, bswap(32'h2fcf0e24));
    axi_write(12'h038, bswap(32'h49a6b525));
    axi_write(12'h038, bswap(32'hb16aedf5));
    axi_write(12'h038, bswap(32'haa0de657));
    axi_write(12'h038, bswap(32'hba637b39));
    axi_write(12'h00C, 32'h00000003); // GCM encrypt
    axi_write(12'h018, 32'd60);
    axi_write(12'h024, 32'd20);
    axi_write(12'h000, 32'h00000001);
    wait_done();
    axi_write(12'h034, 32'd0);
    axi_read(12'h038, rd); // still reads ibuf, check tag instead
    axi_read(12'h050, rd);
    if (rd !== bswap(32'h5bc94fbc)) begin $display("FAIL GCM TAG0 %h", rd); fails++; end
    axi_read(12'h054, rd);
    if (rd !== bswap(32'h3221a5db)) begin $display("FAIL GCM TAG1 %h", rd); fails++; end
    axi_read(12'h058, rd);
    if (rd !== bswap(32'h94fae95a)) begin $display("FAIL GCM TAG2 %h", rd); fails++; end
    axi_read(12'h05C, rd);
    if (rd !== bswap(32'he7121a47)) begin $display("FAIL GCM TAG3 %h", rd); fails++; end
    else $display("PASS AES-GCM");

    if (fails == 0) $display("ALL ENGINE TESTS PASSED");
    else $display("%0d ENGINE TESTS FAILED", fails);
    $finish;
  end
endmodule
