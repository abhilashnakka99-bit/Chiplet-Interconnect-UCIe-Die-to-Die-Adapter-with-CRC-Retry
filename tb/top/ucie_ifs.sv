// =============================================================================
// ucie_ifs.sv  --  SystemVerilog interfaces used by the testbench
// -----------------------------------------------------------------------------
// BEGINNER NOTE:
//   An "interface" bundles a group of wires. The UVM classes cannot touch
//   module ports directly, so tb_top creates interface instances, connects
//   them to the DUT, and hands a *virtual interface* (a handle/pointer to the
//   interface) to the UVM components through uvm_config_db.
// =============================================================================

// -----------------------------------------------------------------------------
// Protocol-layer (FDI-like) interface: one per die.
// -----------------------------------------------------------------------------
interface ucie_fdi_if (input logic clk, input logic rst_n);
  import ucie_pkg::*;

  // TX: protocol layer -> adapter
  logic               lp_valid;
  logic [FDI_W-1:0]   lp_data;
  logic               pl_trdy;
  // RX: adapter -> protocol layer
  logic               pl_valid;
  logic [FDI_W-1:0]   pl_data;
  // link control
  logic               lp_state_req;
  logic [1:0]         lp_pm_req;
  logic               lp_wake_req;
  logic               lp_retrain_req;
  logic [7:0]         cfg_caps;
  logic [3:0]         pl_state_sts;
  logic               pl_link_up;
  // status counters
  logic [15:0]        st_crc_err_cnt;
  logic [15:0]        st_replay_cnt;
  logic [15:0]        st_retrain_cnt;
  logic [N_PHY-1:0]   st_rx_lane_mask;
  logic [N_PHY-1:0]   st_tx_lane_mask;
  logic [1:0]         st_err_cause;
endinterface

// -----------------------------------------------------------------------------
// Internal-event interface: one per die. tb_top wires DUT-internal pulses to
// it (hierarchical references) so the link monitor can build coverage.
// -----------------------------------------------------------------------------
interface ucie_evt_if (input logic clk, input logic rst_n);
  import ucie_pkg::*;
  logic [3:0]       state;
  logic             crc_err, seq_ahead, seq_dup, nak_sent;
  logic             replay_nak, replay_tmo, replay_rtr, escalate;
  logic             sent_new, sent_replay;
  logic [SEQ_W-1:0] outstanding;
  logic             sb_rx_valid, sb_perr, sb_drop;
  logic [7:0]       sb_rx_op;
  logic             train_done;
  logic [N_PHY-1:0] train_mask;
  logic [1:0]       pm_type;
  logic             pm_resp_role;
  logic [1:0]       err_cause;
endinterface

// -----------------------------------------------------------------------------
// Channel knobs: the UVM tests write these to inject errors in the behavioral
// PHY/channel model. Index 0 = die A -> die B, index 1 = die B -> die A.
// -----------------------------------------------------------------------------
interface ucie_chan_if (input logic clk);
  import ucie_pkg::*;
  int unsigned      flit_err_ppm [2];  // prob. (parts per million) a mainband
                                       // transfer gets 1-3 random bit flips
  int unsigned      drop_ppm     [2];  // prob. a flit is dropped entirely
  bit               inject_crc   [2];  // one-shot: corrupt the next flit
  bit               inject_drop  [2];  // one-shot: drop the next flit
  bit               drop_data    [2];  // one-shot: drop the next DATA flit
  logic [N_PHY-1:0] stuck_mask   [2];  // physical lanes stuck at 0
  bit               sb_corrupt   [2];  // one-shot: flip a bit of next SB frame
  int unsigned      latency;           // mainband latency in cycles (1..31)

  // statistics updated by the channel model
  int unsigned      n_corrupt [2];
  int unsigned      n_drop    [2];
  int unsigned      n_sb_corrupt [2];
endinterface
