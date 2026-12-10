// =============================================================================
// ucie_lane_trainer.sv
// -----------------------------------------------------------------------------
// Mainband lane test used during LANE_TRAIN (models UCIe MBINIT/MBTRAIN
// lane-repair steps in a simplified way).
//
// TX: every physical lane sends its own 34-bit pattern, inverted every other
//     cycle  (P, ~P, P, ~P ...).
// RX: after a SETTLE period (lets the partner enter training too), watch the
//     lanes for WIN valid cycles. A cycle is "good" for lane p if the data is
//     P or ~P and differs from the previous cycle (it toggled). A lane with
//     more than ERR_MAX bad cycles is reported bad.
//
// A stuck lane fails every cycle; a few random bit errors do not condemn an
// otherwise healthy lane (ERR_MAX tolerance).
// =============================================================================
module ucie_lane_trainer
#(
  parameter int SETTLE  = 256,
  parameter int WIN     = 64,
  parameter int ERR_MAX = 8
)(
  input  logic             clk,
  input  logic             rst_n,

  input  logic             start_i,       // pulse when LANE_TRAIN is entered

  // TX pattern generator
  output logic [ucie_pkg::PHY_W-1:0] tx_pattern_o,

  // RX checker
  input  logic             rx_valid_i,
  input  logic [ucie_pkg::PHY_W-1:0] rx_data_i,
  output logic             done_o,
  output logic [ucie_pkg::N_PHY-1:0] bad_mask_o
);

  // ------------------------------------------------------------- TX side
  logic tx_phase;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) tx_phase <= 1'b0;
    else        tx_phase <= ~tx_phase;

  always_comb begin
    for (int p = 0; p < ucie_pkg::N_PHY; p = p + 1)
      tx_pattern_o[p*ucie_pkg::LANE_W +: ucie_pkg::LANE_W] = tx_phase ? ~ucie_pkg::lane_pattern(5'(p)) : ucie_pkg::lane_pattern(5'(p));
  end

  // ------------------------------------------------------------- RX side
  localparam int CW = $clog2(SETTLE + WIN + 2);
  localparam int EW = $clog2(WIN + 1);

  typedef enum logic [1:0] {T_IDLE, T_SETTLE, T_CHECK, T_DONE} tstate_e;
  tstate_e          st;
  logic [CW-1:0]    cnt;
  logic             first;
  logic [ucie_pkg::PHY_W-1:0] prev;
  logic [EW-1:0]    errs [0:ucie_pkg::N_PHY-1];

  logic [ucie_pkg::N_PHY-1:0] lane_ok;
  always_comb begin
    for (int p = 0; p < ucie_pkg::N_PHY; p = p + 1) begin
      lane_ok[p] = ((rx_data_i[p*ucie_pkg::LANE_W +: ucie_pkg::LANE_W] ==  ucie_pkg::lane_pattern(5'(p))) ||
                    (rx_data_i[p*ucie_pkg::LANE_W +: ucie_pkg::LANE_W] == ~ucie_pkg::lane_pattern(5'(p)))) &&
                   (first || (rx_data_i[p*ucie_pkg::LANE_W +: ucie_pkg::LANE_W] != prev[p*ucie_pkg::LANE_W +: ucie_pkg::LANE_W]));
    end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      st         <= T_IDLE;
      cnt        <= '0;
      first      <= 1'b1;
      prev       <= '0;
      bad_mask_o <= '0;
      for (int p = 0; p < ucie_pkg::N_PHY; p = p + 1) errs[p] <= '0;
    end else begin
      if (start_i) begin
        st    <= T_SETTLE;
        cnt   <= '0;
        first <= 1'b1;
        for (int p = 0; p < ucie_pkg::N_PHY; p = p + 1) errs[p] <= '0;
      end else begin
        case (st)
          T_SETTLE: begin
            cnt <= cnt + 1'b1;
            if (cnt == CW'(SETTLE - 1)) begin
              st  <= T_CHECK;
              cnt <= '0;
            end
          end
          T_CHECK: if (rx_valid_i) begin
            prev  <= rx_data_i;
            first <= 1'b0;
            cnt   <= cnt + 1'b1;
            for (int p = 0; p < ucie_pkg::N_PHY; p = p + 1)
              if (!lane_ok[p] && errs[p] != EW'(WIN)) errs[p] <= errs[p] + 1'b1;
            if (cnt == CW'(WIN - 1)) st <= T_DONE;
          end
          T_DONE: begin
            for (int p = 0; p < ucie_pkg::N_PHY; p = p + 1) bad_mask_o[p] <= (errs[p] > EW'(ERR_MAX));
          end
          default: ;
        endcase
      end
    end
  end

  // done one cycle after T_DONE so bad_mask_o is already updated
  logic done_q;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)       done_q <= 1'b0;
    else if (start_i) done_q <= 1'b0;
    else              done_q <= (st == T_DONE);
  assign done_o = done_q && (st == T_DONE);

endmodule
