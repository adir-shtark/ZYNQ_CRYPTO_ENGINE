`timescale 1ns / 1ps

package aes_pkg;
  localparam logic [7:0] SBOX[256] = '{
    8'h63, 8'h7c, 8'h77, 8'h7b, 8'hf2, 8'h6b, 8'h6f, 8'hc5, 8'h30, 8'h01, 8'h67, 8'h2b, 8'hfe, 8'hd7, 8'hab, 8'h76,
    8'hca, 8'h82, 8'hc9, 8'h7d, 8'hfa, 8'h59, 8'h47, 8'hf0, 8'had, 8'hd4, 8'ha2, 8'haf, 8'h9c, 8'ha4, 8'h72, 8'hc0,
    8'hb7, 8'hfd, 8'h93, 8'h26, 8'h36, 8'h3f, 8'hf7, 8'hcc, 8'h34, 8'ha5, 8'he5, 8'hf1, 8'h71, 8'hd8, 8'h31, 8'h15,
    8'h04, 8'hc7, 8'h23, 8'hc3, 8'h18, 8'h96, 8'h05, 8'h9a, 8'h07, 8'h12, 8'h80, 8'he2, 8'heb, 8'h27, 8'hb2, 8'h75,
    8'h09, 8'h83, 8'h2c, 8'h1a, 8'h1b, 8'h6e, 8'h5a, 8'ha0, 8'h52, 8'h3b, 8'hd6, 8'hb3, 8'h29, 8'he3, 8'h2f, 8'h84,
    8'h53, 8'hd1, 8'h00, 8'hed, 8'h20, 8'hfc, 8'hb1, 8'h5b, 8'h6a, 8'hcb, 8'hbe, 8'h39, 8'h4a, 8'h4c, 8'h58, 8'hcf,
    8'hd0, 8'hef, 8'haa, 8'hfb, 8'h43, 8'h4d, 8'h33, 8'h85, 8'h45, 8'hf9, 8'h02, 8'h7f, 8'h50, 8'h3c, 8'h9f, 8'ha8,
    8'h51, 8'ha3, 8'h40, 8'h8f, 8'h92, 8'h9d, 8'h38, 8'hf5, 8'hbc, 8'hb6, 8'hda, 8'h21, 8'h10, 8'hff, 8'hf3, 8'hd2,
    8'hcd, 8'h0c, 8'h13, 8'hec, 8'h5f, 8'h97, 8'h44, 8'h17, 8'hc4, 8'ha7, 8'h7e, 8'h3d, 8'h64, 8'h5d, 8'h19, 8'h73,
    8'h60, 8'h81, 8'h4f, 8'hdc, 8'h22, 8'h2a, 8'h90, 8'h88, 8'h46, 8'hee, 8'hb8, 8'h14, 8'hde, 8'h5e, 8'h0b, 8'hdb,
    8'he0, 8'h32, 8'h3a, 8'h0a, 8'h49, 8'h06, 8'h24, 8'h5c, 8'hc2, 8'hd3, 8'hac, 8'h62, 8'h91, 8'h95, 8'he4, 8'h79,
    8'he7, 8'hc8, 8'h37, 8'h6d, 8'h8d, 8'hd5, 8'h4e, 8'ha9, 8'h6c, 8'h56, 8'hf4, 8'hea, 8'h65, 8'h7a, 8'hae, 8'h08,
    8'hba, 8'h78, 8'h25, 8'h2e, 8'h1c, 8'ha6, 8'hb4, 8'hc6, 8'he8, 8'hdd, 8'h74, 8'h1f, 8'h4b, 8'hbd, 8'h8b, 8'h8a,
    8'h70, 8'h3e, 8'hb5, 8'h66, 8'h48, 8'h03, 8'hf6, 8'h0e, 8'h61, 8'h35, 8'h57, 8'hb9, 8'h86, 8'hc1, 8'h1d, 8'h9e,
    8'he1, 8'hf8, 8'h98, 8'h11, 8'h69, 8'hd9, 8'h8e, 8'h94, 8'h9b, 8'h1e, 8'h87, 8'he9, 8'hce, 8'h55, 8'h28, 8'hdf,
    8'h8c, 8'ha1, 8'h89, 8'h0d, 8'hbf, 8'he6, 8'h42, 8'h68, 8'h41, 8'h99, 8'h2d, 8'h0f, 8'hb0, 8'h54, 8'hbb, 8'h16
  };

  localparam logic [7:0] INV_SBOX[256] = '{
    8'h52, 8'h09, 8'h6a, 8'hd5, 8'h30, 8'h36, 8'ha5, 8'h38, 8'hbf, 8'h40, 8'ha3, 8'h9e, 8'h81, 8'hf3, 8'hd7, 8'hfb,
    8'h7c, 8'he3, 8'h39, 8'h82, 8'h9b, 8'h2f, 8'hff, 8'h87, 8'h34, 8'h8e, 8'h43, 8'h44, 8'hc4, 8'hde, 8'he9, 8'hcb,
    8'h54, 8'h7b, 8'h94, 8'h32, 8'ha6, 8'hc2, 8'h23, 8'h3d, 8'hee, 8'h4c, 8'h95, 8'h0b, 8'h42, 8'hfa, 8'hc3, 8'h4e,
    8'h08, 8'h2e, 8'ha1, 8'h66, 8'h28, 8'hd9, 8'h24, 8'hb2, 8'h76, 8'h5b, 8'ha2, 8'h49, 8'h6d, 8'h8b, 8'hd1, 8'h25,
    8'h72, 8'hf8, 8'hf6, 8'h64, 8'h86, 8'h68, 8'h98, 8'h16, 8'hd4, 8'ha4, 8'h5c, 8'hcc, 8'h5d, 8'h65, 8'hb6, 8'h92,
    8'h6c, 8'h70, 8'h48, 8'h50, 8'hfd, 8'hed, 8'hb9, 8'hda, 8'h5e, 8'h15, 8'h46, 8'h57, 8'ha7, 8'h8d, 8'h9d, 8'h84,
    8'h90, 8'hd8, 8'hab, 8'h00, 8'h8c, 8'hbc, 8'hd3, 8'h0a, 8'hf7, 8'he4, 8'h58, 8'h05, 8'hb8, 8'hb3, 8'h45, 8'h06,
    8'hd0, 8'h2c, 8'h1e, 8'h8f, 8'hca, 8'h3f, 8'h0f, 8'h02, 8'hc1, 8'haf, 8'hbd, 8'h03, 8'h01, 8'h13, 8'h8a, 8'h6b,
    8'h3a, 8'h91, 8'h11, 8'h41, 8'h4f, 8'h67, 8'hdc, 8'hea, 8'h97, 8'hf2, 8'hcf, 8'hce, 8'hf0, 8'hb4, 8'he6, 8'h73,
    8'h96, 8'hac, 8'h74, 8'h22, 8'he7, 8'had, 8'h35, 8'h85, 8'he2, 8'hf9, 8'h37, 8'he8, 8'h1c, 8'h75, 8'hdf, 8'h6e,
    8'h47, 8'hf1, 8'h1a, 8'h71, 8'h1d, 8'h29, 8'hc5, 8'h89, 8'h6f, 8'hb7, 8'h62, 8'h0e, 8'haa, 8'h18, 8'hbe, 8'h1b,
    8'hfc, 8'h56, 8'h3e, 8'h4b, 8'hc6, 8'hd2, 8'h79, 8'h20, 8'h9a, 8'hdb, 8'hc0, 8'hfe, 8'h78, 8'hcd, 8'h5a, 8'hf4,
    8'h1f, 8'hdd, 8'ha8, 8'h33, 8'h88, 8'h07, 8'hc7, 8'h31, 8'hb1, 8'h12, 8'h10, 8'h59, 8'h27, 8'h80, 8'hec, 8'h5f,
    8'h60, 8'h51, 8'h7f, 8'ha9, 8'h19, 8'hb5, 8'h4a, 8'h0d, 8'h2d, 8'he5, 8'h7a, 8'h9f, 8'h93, 8'hc9, 8'h9c, 8'hef,
    8'ha0, 8'he0, 8'h3b, 8'h4d, 8'hae, 8'h2a, 8'hf5, 8'hb0, 8'hc8, 8'heb, 8'hbb, 8'h3c, 8'h83, 8'h53, 8'h99, 8'h61,
    8'h17, 8'h2b, 8'h04, 8'h7e, 8'hba, 8'h77, 8'hd6, 8'h26, 8'he1, 8'h69, 8'h14, 8'h63, 8'h55, 8'h21, 8'h0c, 8'h7d
  };

  function automatic [7:0] sbox(input [7:0] x);
    sbox = SBOX[x];
  endfunction

  function automatic [7:0] inv_sbox(input [7:0] x);
    inv_sbox = INV_SBOX[x];
  endfunction

  function automatic [7:0] xtime(input [7:0] x);
    xtime = {x[6:0], 1'b0} ^ (8'h1b & {8{x[7]}});
  endfunction

  function automatic [7:0] mul2(input [7:0] x); mul2 = xtime(x); endfunction
  function automatic [7:0] mul3(input [7:0] x); mul3 = xtime(x) ^ x; endfunction
  function automatic [7:0] mul9(input [7:0] x); mul9 = xtime(xtime(xtime(x))) ^ x; endfunction
  function automatic [7:0] mulb(input [7:0] x); mulb = xtime(xtime(xtime(x))) ^ xtime(x) ^ x; endfunction
  function automatic [7:0] muld(input [7:0] x); muld = xtime(xtime(xtime(x))) ^ xtime(xtime(x)) ^ x; endfunction
  function automatic [7:0] mule(input [7:0] x); mule = xtime(xtime(xtime(x))) ^ xtime(xtime(x)) ^ xtime(x); endfunction

  function automatic [127:0] sub_bytes(input [127:0] s);
    integer i;
    for (i = 0; i < 16; i = i + 1)
      sub_bytes[127 - i*8 -: 8] = sbox(s[127 - i*8 -: 8]);
  endfunction

  function automatic [127:0] inv_sub_bytes(input [127:0] s);
    integer i;
    for (i = 0; i < 16; i = i + 1)
      inv_sub_bytes[127 - i*8 -: 8] = inv_sbox(s[127 - i*8 -: 8]);
  endfunction

  // State bytes: s0 s1 s2 s3 / s4 s5 s6 s7 / s8 s9 s10 s11 / s12 s13 s14 s15
  // stored as [127:120]=s0 ... [7:0]=s15, column-major.
  function automatic [127:0] shift_rows(input [127:0] s);
    logic [7:0] b[16];
    integer i;
    for (i = 0; i < 16; i = i + 1) b[i] = s[127 - i*8 -: 8];
    shift_rows = {
      b[0],  b[5],  b[10], b[15],
      b[4],  b[9],  b[14], b[3],
      b[8],  b[13], b[2],  b[7],
      b[12], b[1],  b[6],  b[11]
    };
  endfunction

  function automatic [127:0] inv_shift_rows(input [127:0] s);
    logic [7:0] b[16];
    integer i;
    for (i = 0; i < 16; i = i + 1) b[i] = s[127 - i*8 -: 8];
    inv_shift_rows = {
      b[0],  b[13], b[10], b[7],
      b[4],  b[1],  b[14], b[11],
      b[8],  b[5],  b[2],  b[15],
      b[12], b[9],  b[6],  b[3]
    };
  endfunction

  function automatic [31:0] mix_column(input [31:0] c);
    logic [7:0] a0, a1, a2, a3;
    a0 = c[31:24]; a1 = c[23:16]; a2 = c[15:8]; a3 = c[7:0];
    mix_column = {
      mul2(a0) ^ mul3(a1) ^ a2 ^ a3,
      a0 ^ mul2(a1) ^ mul3(a2) ^ a3,
      a0 ^ a1 ^ mul2(a2) ^ mul3(a3),
      mul3(a0) ^ a1 ^ a2 ^ mul2(a3)
    };
  endfunction

  function automatic [31:0] inv_mix_column(input [31:0] c);
    logic [7:0] a0, a1, a2, a3;
    a0 = c[31:24]; a1 = c[23:16]; a2 = c[15:8]; a3 = c[7:0];
    inv_mix_column = {
      mule(a0) ^ mulb(a1) ^ muld(a2) ^ mul9(a3),
      mul9(a0) ^ mule(a1) ^ mulb(a2) ^ muld(a3),
      muld(a0) ^ mul9(a1) ^ mule(a2) ^ mulb(a3),
      mulb(a0) ^ muld(a1) ^ mul9(a2) ^ mule(a3)
    };
  endfunction

  function automatic [127:0] mix_columns(input [127:0] s);
    mix_columns = {
      mix_column(s[127:96]),
      mix_column(s[95:64]),
      mix_column(s[63:32]),
      mix_column(s[31:0])
    };
  endfunction

  function automatic [127:0] inv_mix_columns(input [127:0] s);
    inv_mix_columns = {
      inv_mix_column(s[127:96]),
      inv_mix_column(s[95:64]),
      inv_mix_column(s[63:32]),
      inv_mix_column(s[31:0])
    };
  endfunction

  function automatic [31:0] sub_word(input [31:0] w);
    sub_word = {sbox(w[31:24]), sbox(w[23:16]), sbox(w[15:8]), sbox(w[7:0])};
  endfunction

  function automatic [31:0] rot_word(input [31:0] w);
    rot_word = {w[23:0], w[31:24]};
  endfunction

  function automatic [7:0] rcon(input int i);
    unique case (i)
      1: rcon = 8'h01; 2: rcon = 8'h02; 3: rcon = 8'h04; 4: rcon = 8'h08;
      5: rcon = 8'h10; 6: rcon = 8'h20; 7: rcon = 8'h40; 8: rcon = 8'h80;
      9: rcon = 8'h1b; 10: rcon = 8'h36; default: rcon = 8'h00;
    endcase
  endfunction
endpackage
