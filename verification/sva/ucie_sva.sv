// =============================================================================
// ucie_sva.sv  --  SystemVerilog Assertions (SVA) for the D2D adapter
// -----------------------------------------------------------------------------
// BEGINNER NOTE:
//   An assertion is a rule the design must ALWAYS obey. The simulator checks
//   it every clock; a violation prints an error with the time and the rule.
//
//     a |-> b    "if a is true this cycle, b must be true THIS cycle"
//     a |=> b    "if a is true this cycle, b must be true NEXT cycle"
//     $past(x)   value of x one clock ago
//     $stable(x) x did not change since last clock
//     disable iff (cond)   switch the check off while cond is true (reset)
//
// These checker modules are attached to the RTL with `bind` (see tb_top), so
// the RTL files stay clean and synthesizable.
// =============================================================================

// ----------------------------------------------------------------------------
// Retry transmitter rules
// ----------------------------------------------------------------------------
module ucie_retry_tx_sva
  import ucie_pkg::*;
#(parameter int DEPTH = 16)
(
  input logic             clk,
  input logic             rst_n,
  input logic             srst,
  input logic             tx_en_i,
  input logic [SEQ_W-1:0] outstanding,
  input logic             flit_valid,
  input logic [1:0]       flit_type,
  input logic             pay_ready,
  input logic             sent_new_o,
  input logic [SEQ_W-1:0] tx_seq,
  input logic             replaying,
  input logic             replay_nak_o,
  input logic             replay_tmo_o,
  input logic             escalate_o
);
  default clocking cb @(posedge clk); endclocking
  default disable iff (!rst_n || srst);

  // The replay buffer can never hold more than DEPTH flits.
  ap_window_bound: assert property (outstanding <= SEQ_W'(DEPTH))
    else $error("[SVA] retry_tx: outstanding=%0d exceeds DEPTH", outstanding);

  // New data is only taken when there is room.
  ap_no_accept_when_full: assert property (pay_ready |-> outstanding < SEQ_W'(DEPTH))
    else $error("[SVA] retry_tx: accepted new flit with full replay buffer");

  // Pacing: never two DATA flits on consecutive cycles (protects RX unpacker).
  ap_data_pacing: assert property (
      (flit_valid && flit_type == FT_DATA) |=> !(flit_valid && flit_type == FT_DATA))
    else $error("[SVA] retry_tx: back-to-back DATA flits");

  // Sequence numbers of new flits increase by exactly one.
  ap_seq_increment: assert property (sent_new_o |=> tx_seq == $past(tx_seq) + 1'b1)
    else $error("[SVA] retry_tx: tx_seq did not increment");

  // A NAK always starts a replay on the next cycle.
  ap_nak_replays: assert property (replay_nak_o |=> replaying)
    else $error("[SVA] retry_tx: NAK did not start a replay");

  // No new data is mixed into a replay.
  ap_no_new_during_replay: assert property (replaying |-> !sent_new_o)
    else $error("[SVA] retry_tx: new flit sent during replay");

  // Flits only flow while the link state allows it.
  ap_quiet_when_disabled: assert property (!tx_en_i |=> !flit_valid)
    else $error("[SVA] retry_tx: flit sent while link not active");

  // Escalation is a single-cycle pulse.
  ap_escalate_pulse: assert property (escalate_o |=> !escalate_o);

  cp_nak_replay:   cover property (replay_nak_o);
  cp_tmo_replay:   cover property (replay_tmo_o);
  cp_window_full:  cover property (outstanding == SEQ_W'(DEPTH));
  cp_escalate:     cover property (escalate_o);
endmodule

// ----------------------------------------------------------------------------
// Retry receiver rules
// ----------------------------------------------------------------------------
module ucie_retry_rx_sva
  import ucie_pkg::*;
(
  input logic             clk,
  input logic             rst_n,
  input logic             srst,
  input logic             v,
  input logic             crc_ok,
  input logic             in_order,
  input logic             deliver_valid,
  input logic [SEQ_W-1:0] exp_seq,
  input logic             nak_sent_o,
  input logic             nak_sched,
  input logic             rem_ack_valid,
  input logic             rem_nak_valid
);
  default clocking cb @(posedge clk); endclocking
  default disable iff (!rst_n || srst);

  // Data is delivered only for a flit that arrived with a good CRC.
  ap_deliver_needs_good_crc: assert property (deliver_valid |-> $past(v && crc_ok))
    else $error("[SVA] retry_rx: delivered a flit with bad CRC");

  // Every delivery advances the expected sequence number by one.
  ap_exp_seq_step: assert property (deliver_valid |-> exp_seq == $past(exp_seq) + 1'b1)
    else $error("[SVA] retry_rx: expected seq did not advance");

  // Only one NAK per error episode.
  ap_single_nak: assert property (nak_sent_o |-> !nak_sched)
    else $error("[SVA] retry_rx: duplicate NAK while one is scheduled");

  // ACK/NAK fields of a corrupted flit are never trusted.
  ap_ignore_bad_hdr: assert property ((v && !crc_ok) |=> !rem_ack_valid && !rem_nak_valid)
    else $error("[SVA] retry_rx: used ACK/NAK from a corrupted flit");

  cp_bad_crc: cover property (v && !crc_ok);
endmodule

// ----------------------------------------------------------------------------
// Link state machine rules
// ----------------------------------------------------------------------------
module ucie_lsm_sva
  import ucie_pkg::*;
(
  input logic             clk,
  input logic             rst_n,
  input logic [3:0]       state_q,
  input logic             lp_state_req,
  input logic             tx_en_o,
  input logic             sb_push_b,
  input logic [N_PHY-1:0] tx_mask_o,
  input logic [N_PHY-1:0] rx_mask_o
);
  default clocking cb @(posedge clk); endclocking
  default disable iff (!rst_n);

  logic [3:0] prev;
  always_ff @(posedge clk) prev <= state_q;
  logic changed;
  assign changed = (state_q != prev);

  // ACTIVE is reached only through the LINKINIT handshake (or a PM abort).
  ap_active_entry: assert property (
      (changed && state_q == LS_ACTIVE) |->
        (prev == LS_LINKINIT || prev == LS_PM_DRAIN || prev == LS_PM_WAIT))
    else $error("[SVA] lsm: illegal entry into ACTIVE from %0d", prev);

  // L1/L2 are entered only from the PM handshake states.
  ap_lowpower_entry: assert property (
      (changed && (state_q == LS_L1 || state_q == LS_L2)) |->
        (prev == LS_PM_DRAIN || prev == LS_PM_WAIT))
    else $error("[SVA] lsm: illegal entry into L1/L2 from %0d", prev);

  // Lane training only follows SBINIT or a retrain trigger, never RESET.
  ap_train_entry: assert property (
      (changed && state_q == LS_LANE_TRAIN) |-> (prev != LS_RESET && prev != LS_L2))
    else $error("[SVA] lsm: illegal entry into LANE_TRAIN from %0d", prev);

  // Removing lp_state_req always takes the link to RESET.
  ap_disable_resets: assert property (!lp_state_req |=> state_q == LS_RESET)
    else $error("[SVA] lsm: lp_state_req=0 did not reset the link");

  // No mainband traffic in low power.
  ap_quiet_in_lp: assert property ((state_q == LS_L1 || state_q == LS_L2) |-> !tx_en_o)
    else $error("[SVA] lsm: transmitting in L1/L2");

  // Never more bad lanes than spares while the link is up.
  ap_lanes_repairable: assert property (state_q == LS_ACTIVE |->
      ($countones(tx_mask_o) <= N_SPARE && $countones(rx_mask_o) <= N_SPARE))
    else $error("[SVA] lsm: ACTIVE with unrepairable lane mask");

  // A sideband request is not re-sent on back-to-back cycles.
  ap_req_spacing: assert property (sb_push_b |=> !sb_push_b);

  cp_l1:        cover property (changed && state_q == LS_L1);
  cp_l2:        cover property (changed && state_q == LS_L2);
  cp_retrain:   cover property (changed && state_q == LS_RETRAIN);
  cp_linkerror: cover property (changed && state_q == LS_LINKERROR);
endmodule

// ----------------------------------------------------------------------------
// Protocol-layer (FDI-like) interface rules on the adapter boundary
// ----------------------------------------------------------------------------
module ucie_fdi_sva
  import ucie_pkg::*;
(
  input logic             clk,
  input logic             rst_n,
  input logic             lp_valid,
  input logic [FDI_W-1:0] lp_data,
  input logic             pl_trdy,
  input logic             pl_valid,
  input logic [3:0]       pl_state_sts,
  input logic             unpacker_overflow,
  input logic             phy_tx_valid
);
  default clocking cb @(posedge clk); endclocking
  default disable iff (!rst_n);

  // Stimulus rule (checks the testbench driver): once valid, data is held
  // until accepted.
  ap_lp_hold: assert property ((lp_valid && !pl_trdy) |=> lp_valid && $stable(lp_data))
    else $error("[SVA] fdi: lp_data changed before pl_trdy");

  // Receive path has no back-pressure, so the unpacker must never overflow.
  ap_no_rx_overflow: assert property (!unpacker_overflow)
    else $error("[SVA] fdi: RX unpacker overflow (flit lost)");

  // helpers (plain == compares; some tools dislike `inside` on 4-state values)
  function automatic bit rx_up(logic [3:0] s);
    return (s == LS_ACTIVE) || (s == LS_PM_DRAIN) || (s == LS_PM_WAIT) || (s == LS_LINKINIT);
  endfunction
  function automatic bit tx_up(logic [3:0] s);
    return (s == LS_LANE_TRAIN) || (s == LS_ACTIVE) || (s == LS_PM_DRAIN) || (s == LS_PM_WAIT);
  endfunction

  // Received data only appears in states where the RX path is enabled, plus
  // the RX pipeline drain after leaving them (remap reg, CRC stage, decide,
  // unpacker: up to 5 cycles).
  ap_rx_only_when_up: assert property (pl_valid |->
      rx_up(pl_state_sts) || rx_up($past(pl_state_sts)) || rx_up($past(pl_state_sts, 2)) ||
      rx_up($past(pl_state_sts, 3)) || rx_up($past(pl_state_sts, 4)) || rx_up($past(pl_state_sts, 5)))
    else $error("[SVA] fdi: pl_valid while link down (state %0d)", pl_state_sts);

  // Mainband is silent outside training / active states (plus the TX
  // pipeline: select, CRC, PHY output register = up to 3 cycles).
  ap_phy_quiet: assert property (phy_tx_valid |->
      tx_up(pl_state_sts) || tx_up($past(pl_state_sts)) ||
      tx_up($past(pl_state_sts, 2)) || tx_up($past(pl_state_sts, 3)))
    else $error("[SVA] fdi: mainband driven in state %0d", pl_state_sts);
endmodule
