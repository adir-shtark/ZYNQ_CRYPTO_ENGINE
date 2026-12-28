`timescale 1ns / 1ps

module tb_cores;
  logic clk = 0;
  logic rst = 1;
  always #5 clk = ~clk;

  // AES
  logic aes_start, aes_dec, aes_k256, aes_busy, aes_done;
  logic [255:0] aes_key;
  logic [127:0] aes_in, aes_out;
  aes_core u_aes (
      .clk(clk), .rst(rst), .start(aes_start), .decrypt(aes_dec),
      .key_256(aes_k256), .key(aes_key), .block_in(aes_in),
      .block_out(aes_out), .busy(aes_busy), .done(aes_done)
  );

  // SHA
  logic sha_init, sha_start, sha_busy, sha_done;
  logic [511:0] sha_block;
  logic [255:0] sha_digest;
  sha256_core u_sha (
      .clk(clk), .rst(rst), .init(sha_init), .start(sha_start),
      .block(sha_block), .digest(sha_digest), .busy(sha_busy), .done(sha_done)
  );

  // GHASH
  logic gh_start, gh_busy, gh_done;
  logic [127:0] gh_h, gh_x, gh_yin, gh_yout;
  ghash_core u_gh (
      .clk(clk), .rst(rst), .start(gh_start), .h(gh_h),
      .x(gh_x), .y_in(gh_yin), .y_out(gh_yout), .busy(gh_busy), .done(gh_done)
  );

  // PKA
  logic pka_start, pka_busy, pka_done, pka_error;
  logic [3:0] pka_op;
  logic [255:0] pka_a, pka_b, pka_n, pka_r;
  pka_core u_pka (
      .clk(clk), .rst(rst), .start(pka_start), .opcode(pka_op),
      .a(pka_a), .b(pka_b), .n(pka_n), .r(pka_r),
      .busy(pka_busy), .done(pka_done), .error(pka_error)
  );

  integer fails = 0;

  task automatic wait_aes_done;
    int t;
    t = 0;
    while (!aes_done) begin
      @(posedge clk);
      t++;
      if (t > 200000) begin
        $display("TIMEOUT waiting for AES done");
        fails++;
        disable wait_aes_done;
      end
    end
    @(posedge clk);
  endtask

  task automatic wait_sha_done;
    int t;
    t = 0;
    while (!sha_done) begin
      @(posedge clk);
      t++;
      if (t > 200000) begin
        $display("TIMEOUT waiting for SHA done");
        fails++;
        disable wait_sha_done;
      end
    end
    @(posedge clk);
  endtask

  task automatic wait_gh_done;
    int t;
    t = 0;
    while (!gh_done) begin
      @(posedge clk);
      t++;
      if (t > 200000) begin
        $display("TIMEOUT waiting for GHASH done");
        fails++;
        disable wait_gh_done;
      end
    end
    @(posedge clk);
  endtask

  task automatic wait_pka_done;
    int t;
    t = 0;
    while (!pka_done) begin
      @(posedge clk);
      t++;
      if (t > 200000) begin
        $display("TIMEOUT waiting for PKA done");
        fails++;
        disable wait_pka_done;
      end
    end
    @(posedge clk);
  endtask

  initial begin
    aes_start = 0; aes_dec = 0; aes_k256 = 0; aes_key = 0; aes_in = 0;
    sha_init = 0; sha_start = 0; sha_block = 0;
    gh_start = 0; gh_h = 0; gh_x = 0; gh_yin = 0;
    pka_start = 0; pka_op = 0; pka_a = 0; pka_b = 0; pka_n = 0;

    repeat (4) @(posedge clk);
    rst = 0;
    repeat (2) @(posedge clk);

    // FIPS-197 AES-128
    aes_k256 = 0;
    aes_dec  = 0;
    aes_key  = {128'd0, 128'h000102030405060708090a0b0c0d0e0f};
    aes_in   = 128'h00112233445566778899aabbccddeeff;
    aes_start = 1; @(posedge clk); aes_start = 0;
    wait_aes_done;
    if (aes_out !== 128'h69c4e0d86a7b0430d8cdb78070b4c55a) begin
      $display("FAIL AES-128 ENC got %h", aes_out);
      fails++;
    end else $display("PASS AES-128 ENC");

    aes_dec = 1;
    aes_in  = 128'h69c4e0d86a7b0430d8cdb78070b4c55a;
    aes_start = 1; @(posedge clk); aes_start = 0;
    wait_aes_done;
    if (aes_out !== 128'h00112233445566778899aabbccddeeff) begin
      $display("FAIL AES-128 DEC got %h", aes_out);
      fails++;
    end else $display("PASS AES-128 DEC");

    // FIPS-197 AES-256
    aes_k256 = 1;
    aes_dec  = 0;
    aes_key  = 256'h000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f;
    aes_in   = 128'h00112233445566778899aabbccddeeff;
    aes_start = 1; @(posedge clk); aes_start = 0;
    wait_aes_done;
    if (aes_out !== 128'h8ea2b7ca516745bfeafc49904b496089) begin
      $display("FAIL AES-256 ENC got %h", aes_out);
      fails++;
    end else $display("PASS AES-256 ENC");

    // SHA-256("abc") padded block
    sha_init = 1; @(posedge clk); sha_init = 0;
    sha_block = 512'h61626380000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000018;
    sha_start = 1; @(posedge clk); sha_start = 0;
    wait_sha_done;
    if (sha_digest !== 256'hba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad) begin
      $display("FAIL SHA-256 got %h", sha_digest);
      fails++;
    end else $display("PASS SHA-256 abc");

    // GHASH: H * 0 = 0
    gh_h = 128'h66e94bd4ef8a2c3b884cfa59ca342b2e;
    gh_x = 128'd0;
    gh_yin = 128'd0;
    gh_start = 1; @(posedge clk); gh_start = 0;
    wait_gh_done;
    if (gh_yout !== 128'd0) begin
      $display("FAIL GHASH zero got %h", gh_yout);
      fails++;
    end else $display("PASS GHASH zero");

    // PKA: 5 * 7 mod (2^255 + 19) wait, use a modulus with bit 255 set.
    // n = 2^255 + 19 is not... 2^255+19 has bit 255 set. Good.
    pka_n = (256'd1 << 255) + 256'd19;
    pka_a = 256'd5;
    pka_b = 256'd7;
    pka_op = 4'd0; // MODMUL
    pka_start = 1; @(posedge clk); pka_start = 0;
    wait_pka_done;
    if (pka_r !== 256'd35) begin
      $display("FAIL PKA MUL got %h", pka_r);
      fails++;
    end else $display("PASS PKA MUL");

    pka_a = 256'd3;
    pka_b = 256'd5;
    pka_op = 4'd1; // MODEXP  3^5 = 243
    pka_start = 1; @(posedge clk); pka_start = 0;
    wait_pka_done;
    if (pka_r !== 256'd243) begin
      $display("FAIL PKA EXP got %h", pka_r);
      fails++;
    end else $display("PASS PKA EXP");

    if (fails == 0) $display("ALL CORE TESTS PASSED");
    else $display("%0d CORE TESTS FAILED", fails);
    $finish;
  end
endmodule
