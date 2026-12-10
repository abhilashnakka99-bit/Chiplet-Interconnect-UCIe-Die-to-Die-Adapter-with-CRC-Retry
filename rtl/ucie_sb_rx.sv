// =============================================================================
// ucie_sb_rx.sv
// -----------------------------------------------------------------------------
// Sideband receiver: de-serializer + parity check.
//
// Idle line is 0. A 1 while idle is a start bit; the next 64 bits are the
// message (LSB first). Messages failing the parity check are discarded and
// reported on perr_o (the sender's periodic re-send recovers).
// =============================================================================
module ucie_sb_rx
(
  input  logic                clk,
  input  logic                rst_n,

  input  logic                sb_in,

  output logic                msg_valid,
  output logic [ucie_pkg::SB_MSG_W-1:0] msg,
  output logic                perr_o
);

  logic                active;
  logic [6:0]          cnt;
  logic [ucie_pkg::SB_MSG_W-1:0] shreg;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      active    <= 1'b0;
      cnt       <= '0;
      shreg     <= '0;
      msg_valid <= 1'b0;
      msg       <= '0;
      perr_o    <= 1'b0;
    end else begin
      msg_valid <= 1'b0;
      perr_o    <= 1'b0;
      if (!active) begin
        if (sb_in) begin            // start bit
          active <= 1'b1;
          cnt    <= '0;
        end
      end else begin
        shreg <= {sb_in, shreg[ucie_pkg::SB_MSG_W-1:1]};   // LSB arrives first
        cnt   <= cnt + 1'b1;
        if (cnt == 7'd63) begin
          active <= 1'b0;
          if (^{sb_in, shreg[ucie_pkg::SB_MSG_W-1:1]} == 1'b0) begin
            msg_valid <= 1'b1;
            msg       <= {sb_in, shreg[ucie_pkg::SB_MSG_W-1:1]};
          end else begin
            perr_o <= 1'b1;
          end
        end
      end
    end
  end

endmodule
