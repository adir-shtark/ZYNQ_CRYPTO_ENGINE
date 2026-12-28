`timescale 1ns / 1ps

// 1024 x 32 distributed RAM with asynchronous read.
(* ram_style = "distributed" *)
module async_ram_1kx32 (
    input  logic        clk,
    input  logic        we,
    input  logic [9:0]  waddr,
    input  logic [31:0] wdata,
    input  logic [9:0]  raddr,
    output logic [31:0] rdata
);
  (* ram_style = "distributed" *) logic [31:0] mem[1024];

  always_ff @(posedge clk) begin
    if (we)
      mem[waddr] <= wdata;
  end

  assign rdata = mem[raddr];
endmodule
