`timescale 1ns / 1ps

// Simple 32-bit AXI4 master. Moves up to 4 KB between DDR and local buffers.
module axi_dma_master (
    input  logic        clk,
    input  logic        rst_n,

    input  logic        start_rd,
    input  logic        start_wr,
    input  logic [31:0] addr,
    input  logic [12:0] nbytes,
    output logic        busy,
    output logic        done,
    output logic        error,

    output logic        buf_we,
    output logic [9:0]  buf_waddr,
    output logic [31:0] buf_wdata,
    output logic [9:0]  buf_raddr,
    input  logic [31:0] buf_rdata,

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
    output logic        m_axi_rready
);
  typedef enum logic [2:0] {
    ST_IDLE, ST_AR, ST_R, ST_AW, ST_W, ST_B, ST_DONE
  } state_t;
  state_t state;

  logic [31:0] cur_addr;
  logic [12:0] remain;
  logic [9:0]  word_idx;
  logic [8:0]  beats;
  logic [8:0]  beat_cnt;
  logic        is_write;

  function automatic [8:0] burst_beats(input [12:0] bytes_left, input [31:0] a);
    logic [12:0] words;
    logic [8:0]  max_beats;
    words = (bytes_left + 13'd3) >> 2;
    // Do not cross a 4 KB boundary.
    max_beats = 9'd16 - a[5:2];
    if (words > 13'd16)
      words = 13'd16;
    if (words > {4'd0, max_beats})
      burst_beats = max_beats;
    else
      burst_beats = words[8:0];
  endfunction

  assign m_axi_awsize  = 3'd2;
  assign m_axi_awburst = 2'b01;
  assign m_axi_arsize  = 3'd2;
  assign m_axi_arburst = 2'b01;
  assign m_axi_wstrb   = 4'hF;
  assign buf_raddr     = word_idx;
  assign m_axi_wdata   = buf_rdata;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      state         <= ST_IDLE;
      busy          <= 1'b0;
      done          <= 1'b0;
      error         <= 1'b0;
      buf_we        <= 1'b0;
      buf_waddr     <= 10'd0;
      buf_wdata     <= 32'd0;
      cur_addr      <= 32'd0;
      remain        <= 13'd0;
      word_idx      <= 10'd0;
      beats         <= 9'd0;
      beat_cnt      <= 9'd0;
      is_write      <= 1'b0;
      m_axi_awaddr  <= 32'd0;
      m_axi_awlen   <= 8'd0;
      m_axi_awvalid <= 1'b0;
      m_axi_wlast   <= 1'b0;
      m_axi_wvalid  <= 1'b0;
      m_axi_bready  <= 1'b0;
      m_axi_araddr  <= 32'd0;
      m_axi_arlen   <= 8'd0;
      m_axi_arvalid <= 1'b0;
      m_axi_rready  <= 1'b0;
    end else begin
      done   <= 1'b0;
      buf_we <= 1'b0;

      unique case (state)
        ST_IDLE: begin
          busy <= 1'b0;
          if (start_rd || start_wr) begin
            busy     <= 1'b1;
            error    <= 1'b0;
            cur_addr <= addr;
            remain   <= nbytes;
            word_idx <= 10'd0;
            is_write <= start_wr;
            if (nbytes == 13'd0) begin
              state <= ST_DONE;
            end else if (start_wr) begin
              state <= ST_AW;
            end else begin
              state <= ST_AR;
            end
          end
        end

        ST_AR: begin
          beats         <= burst_beats(remain, cur_addr);
          m_axi_araddr  <= cur_addr;
          m_axi_arlen   <= burst_beats(remain, cur_addr) - 9'd1;
          m_axi_arvalid <= 1'b1;
          m_axi_rready  <= 1'b1;
          beat_cnt      <= 9'd0;
          if (m_axi_arvalid && m_axi_arready) begin
            m_axi_arvalid <= 1'b0;
            state         <= ST_R;
          end
        end

        ST_R: begin
          if (m_axi_rvalid && m_axi_rready) begin
            buf_we    <= 1'b1;
            buf_waddr <= word_idx;
            buf_wdata <= m_axi_rdata;
            word_idx  <= word_idx + 10'd1;
            beat_cnt  <= beat_cnt + 9'd1;
            if (m_axi_rresp != 2'b00)
              error <= 1'b1;
            if (m_axi_rlast) begin
              m_axi_rready <= 1'b0;
              cur_addr     <= cur_addr + {21'd0, beats, 2'b00};
              if (remain <= {2'd0, beats, 2'b00})
                remain <= 13'd0;
              else
                remain <= remain - {2'd0, beats, 2'b00};
              if (remain <= {2'd0, beats, 2'b00} || error)
                state <= ST_DONE;
              else
                state <= ST_AR;
            end
          end
        end

        ST_AW: begin
          beats         <= burst_beats(remain, cur_addr);
          m_axi_awaddr  <= cur_addr;
          m_axi_awlen   <= burst_beats(remain, cur_addr) - 9'd1;
          m_axi_awvalid <= 1'b1;
          beat_cnt      <= 9'd0;
          if (m_axi_awvalid && m_axi_awready) begin
            m_axi_awvalid <= 1'b0;
            m_axi_wvalid  <= 1'b1;
            m_axi_wlast   <= (burst_beats(remain, cur_addr) == 9'd1);
            state         <= ST_W;
          end
        end

        ST_W: begin
          if (m_axi_wvalid && m_axi_wready) begin
            if (beat_cnt == beats - 9'd1) begin
              m_axi_wvalid <= 1'b0;
              m_axi_wlast  <= 1'b0;
              m_axi_bready <= 1'b1;
              state        <= ST_B;
            end else begin
              beat_cnt    <= beat_cnt + 9'd1;
              word_idx    <= word_idx + 10'd1;
              m_axi_wlast <= (beat_cnt + 9'd1 == beats - 9'd1);
            end
          end
        end

        ST_B: begin
          if (m_axi_bvalid && m_axi_bready) begin
            m_axi_bready <= 1'b0;
            if (m_axi_bresp != 2'b00)
              error <= 1'b1;
            word_idx <= word_idx + 10'd1;
            cur_addr <= cur_addr + {21'd0, beats, 2'b00};
            if (remain <= {2'd0, beats, 2'b00})
              remain <= 13'd0;
            else
              remain <= remain - {2'd0, beats, 2'b00};
            if (remain <= {2'd0, beats, 2'b00} || error)
              state <= ST_DONE;
            else
              state <= ST_AW;
          end
        end

        ST_DONE: begin
          busy  <= 1'b0;
          done  <= 1'b1;
          state <= ST_IDLE;
        end

        default: state <= ST_IDLE;
      endcase
    end
  end
endmodule
