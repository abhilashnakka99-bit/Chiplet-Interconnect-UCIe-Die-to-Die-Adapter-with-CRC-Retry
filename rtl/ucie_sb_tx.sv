// =============================================================================
// ucie_sb_tx.sv
// -----------------------------------------------------------------------------
// Sideband transmitter: a 4-entry message FIFO + a serializer.
//
// UCIe has a slow, always-available "sideband" next to the fast mainband.
// It carries link-management messages (parameter exchange, training
// results, retrain and power-management requests) and works even when the
// mainband is down.
//
// Here each 64-bit message is sent on a 1-bit wire as:
//     1 start bit (=1), 64 data bits LSB-first, 1 idle bit (=0)
// i.e. 66 cycles per message.
//
// Both push ports are registered on entry (one cycle of latency) so the
// link state machine's decode logic and the FIFO write are in separate cycles.
//
// Two push ports: port A (responses, higher priority) and port B (requests).
// Both can push in the same cycle. If the FIFO is full a push is dropped;
// the link state machine re-sends requests periodically, so a dropped message
// only costs time.
// =============================================================================
module ucie_sb_tx
#(
  parameter int DEPTH = 4
)(
  input  logic                clk,
  input  logic                rst_n,

  input  logic                push_a,
  input  logic [ucie_pkg::SB_MSG_W-1:0] msg_a,
  input  logic                push_b,
  input  logic [ucie_pkg::SB_MSG_W-1:0] msg_b,

  output logic                sb_out,
  output logic                busy_o,      // serializer active
  output logic                drop_o       // a push was dropped (FIFO full)
);

  localparam int AW = $clog2(DEPTH);

  logic [ucie_pkg::SB_MSG_W-1:0] fifo [0:DEPTH-1];
  logic [AW-1:0]       wr_ptr, rd_ptr;
  logic [AW:0]         count;

  // ------------------------------------------------ input staging registers
  logic                          pa_q, pb_q;
  logic [ucie_pkg::SB_MSG_W-1:0] ma_q, mb_q;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      pa_q <= 1'b0; pb_q <= 1'b0; ma_q <= '0; mb_q <= '0;
    end else begin
      pa_q <= push_a; pb_q <= push_b; ma_q <= msg_a; mb_q <= msg_b;
    end
  end

  // ------------------------------------------------ FIFO with 2 write ports
  logic        pop;
  logic        acc_a, acc_b;
  logic [AW:0] free_slots;
  assign free_slots = (AW+1)'(DEPTH) - count;
  assign acc_a = pa_q && (free_slots >= 1);
  assign acc_b = pb_q && (free_slots >= (acc_a ? 2 : 1));
  assign drop_o = (pa_q && !acc_a) || (pb_q && !acc_b);

  // ------------------------------------------------------------ serializer
  logic [ucie_pkg::SB_MSG_W+1:0] shreg;     // {idle, data[63:0], start}
  logic [6:0]          bits_left;

  assign pop    = (bits_left == 0) && (count != 0);
  assign sb_out = (bits_left != 0) ? shreg[0] : 1'b0;
  assign busy_o = (bits_left != 0);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      wr_ptr    <= '0;
      rd_ptr    <= '0;
      count     <= '0;
      shreg     <= '0;
      bits_left <= '0;
    end else begin
      // writes
      if (acc_a && acc_b) begin
        fifo[wr_ptr]          <= ma_q;
        fifo[wr_ptr + 1'b1]   <= mb_q;
        wr_ptr                <= wr_ptr + 2'd2;
      end else if (acc_a) begin
        fifo[wr_ptr] <= ma_q;
        wr_ptr       <= wr_ptr + 1'b1;
      end else if (acc_b) begin
        fifo[wr_ptr] <= mb_q;
        wr_ptr       <= wr_ptr + 1'b1;
      end
      count <= count + (AW+1)'(acc_a) + (AW+1)'(acc_b) - (AW+1)'(pop);

      // serializer
      if (pop) begin
        shreg     <= {1'b0, fifo[rd_ptr], 1'b1};
        rd_ptr    <= rd_ptr + 1'b1;
        bits_left <= 7'd66;
      end else if (bits_left != 0) begin
        shreg     <= {1'b0, shreg[ucie_pkg::SB_MSG_W+1:1]};
        bits_left <= bits_left - 1'b1;
      end
    end
  end

endmodule
