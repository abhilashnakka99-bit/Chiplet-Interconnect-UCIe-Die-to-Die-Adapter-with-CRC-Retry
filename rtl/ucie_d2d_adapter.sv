// =============================================================================
// ucie_d2d_adapter.sv  --  TOP LEVEL of one die's Die-to-Die Adapter
// -----------------------------------------------------------------------------
//
//            Protocol layer (e.g. PCIe/CXL/streaming)  -- FDI-like interface
//                 |  lp_valid/lp_data/pl_trdy        ^  pl_valid/pl_data
//                 v                                  |
//          +--------------+                   +---------------+
//          | tx_packer    |  2 x 32B -> 64B   | rx_unpacker   |  64B -> 2 x 32B
//          +--------------+                   +---------------+
//                 v                                  ^
//          +--------------+  ACK/NAK info     +---------------+
//          | retry_tx     |<----------------->| retry_rx      |
//          | seq,replay,  |                   | CRC check,    |
//          | CRC gen      |                   | seq check     |
//          +--------------+                   +---------------+
//                 v 544b flit                        ^ 544b flit
//          +--------------+                   +---------------+
//          | lane_remap_tx|  16 -> 18 lanes   | lane_remap_rx |
//          +--------------+                   +---------------+
//                 v  (or training pattern)           ^  (and lane_trainer)
//      ============ mainband: 18 lanes x 34 bits  (RDI-like) ============
//
//          ucie_lsm  <--->  sb_tx / sb_rx   ======  sideband (1 wire each way)
//
// =============================================================================
module ucie_d2d_adapter
#(
  parameter int REPLAY_DEPTH   = 16,
  parameter int REPLAY_TIMEOUT = 256,
  parameter int MAX_REPLAY     = 4,
  parameter int SB_RESEND      = 512,
  parameter int HS_TIMEOUT     = 20000,
  parameter int TRAIN_SETTLE   = 256,
  parameter int TRAIN_WIN      = 64
)(
  input  logic               clk,
  input  logic               rst_n,

  // ------------------------------------------------ protocol layer (FDI-like)
  input  logic               lp_valid,
  input  logic [ucie_pkg::FDI_W-1:0]   lp_data,
  output logic               pl_trdy,
  output logic               pl_valid,
  output logic [ucie_pkg::FDI_W-1:0]   pl_data,

  input  logic               lp_state_req,
  input  logic [1:0]         lp_pm_req,
  input  logic               lp_wake_req,
  input  logic               lp_retrain_req,
  input  logic [7:0]         cfg_caps,
  output logic [3:0]         pl_state_sts,
  output logic               pl_link_up,

  // ------------------------------------------------ mainband (RDI-like)
  output logic               phy_tx_valid,
  output logic [ucie_pkg::PHY_W-1:0]   phy_tx_data,
  input  logic               phy_rx_valid,
  input  logic [ucie_pkg::PHY_W-1:0]   phy_rx_data,

  // ------------------------------------------------ sideband
  output logic               sb_tx,
  input  logic               sb_rx,

  // ------------------------------------------------ status counters
  output logic [15:0]        st_crc_err_cnt,
  output logic [15:0]        st_replay_cnt,
  output logic [15:0]        st_retrain_cnt,
  output logic [ucie_pkg::N_PHY-1:0]   st_rx_lane_mask,
  output logic [ucie_pkg::N_PHY-1:0]   st_tx_lane_mask,
  output logic [1:0]         st_err_cause
);

  // ------------------------------------------------------------- wires
  logic                 retry_srst, tx_en, rx_en, packer_accept, retry_accept;
  logic                 replay_start, train_mode, train_start;
  logic [ucie_pkg::N_PHY-1:0]     tx_mask, rx_mask;

  logic                 pay_valid, pay_ready, packer_empty;
  logic [ucie_pkg::PAYLOAD_W-1:0] pay_data;

  logic                 rem_ack_valid, rem_nak_valid;
  logic [ucie_pkg::SEQ_W-1:0]     rem_ack_seq,   rem_nak_seq;
  logic                 loc_cmd_valid;
  logic [1:0]           loc_cmd;
  logic [ucie_pkg::SEQ_W-1:0]     loc_cmd_seq;

  logic                 tx_flit_valid;
  logic [ucie_pkg::FLIT_W-1:0]    tx_flit, rx_flit;
  logic [ucie_pkg::SEQ_W-1:0]     outstanding;
  logic                 escalate;
  logic                 replay_nak, replay_tmo, replay_rtr;

  logic                 dlv_valid;
  logic [ucie_pkg::PAYLOAD_W-1:0] dlv_data;
  logic                 crc_err;

  logic [ucie_pkg::PHY_W-1:0]     tx_mapped, train_pattern;
  logic                 train_done;
  logic [ucie_pkg::N_PHY-1:0]     train_mask;

  logic                 sb_push_a, sb_push_b, sb_rx_valid;
  logic [ucie_pkg::SB_MSG_W-1:0]  sb_msg_a, sb_msg_b, sb_rx_msg;

  // ------------------------------------------------------------- TX path
  ucie_tx_packer u_packer (
    .clk, .rst_n, .srst(retry_srst),
    .accept_new_i(packer_accept),
    .lp_valid, .lp_data, .pl_trdy,
    .pay_valid, .pay_data, .pay_ready,
    .empty_o(packer_empty)
  );

  ucie_retry_tx #(
    .DEPTH(REPLAY_DEPTH), .TIMEOUT(REPLAY_TIMEOUT), .MAX_REPLAY(MAX_REPLAY)
  ) u_retry_tx (
    .clk, .rst_n, .srst(retry_srst),
    .tx_en_i(tx_en), .accept_new_i(retry_accept), .replay_start_i(replay_start),
    .pay_valid, .pay_data, .pay_ready,
    .rem_ack_valid, .rem_ack_seq, .rem_nak_valid, .rem_nak_seq,
    .loc_cmd_valid, .loc_cmd, .loc_cmd_seq,
    .flit_valid(tx_flit_valid), .flit(tx_flit),
    .outstanding_o(outstanding), .escalate_o(escalate),
    .replay_nak_o(replay_nak), .replay_tmo_o(replay_tmo), .replay_rtr_o(replay_rtr),
    .sent_new_o(), .sent_replay_o(), .tx_seq_o(), .ack_ptr_o()
  );

  ucie_lane_remap_tx u_remap_tx (.clk, .rst_n, .flit_i(tx_flit), .bad_mask_i(tx_mask), .phy_o(tx_mapped));

  // Registered PHY outputs (TIMING: no logic between flop and output pin)
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      phy_tx_valid <= 1'b0;
      phy_tx_data  <= '0;
    end else begin
      phy_tx_valid <= train_mode || tx_flit_valid;
      phy_tx_data  <= train_mode ? train_pattern : tx_mapped;
    end
  end

  // ------------------------------------------------------------- RX path
  ucie_lane_remap_rx u_remap_rx (.clk, .rst_n, .phy_i(phy_rx_data), .bad_mask_i(rx_mask), .flit_o(rx_flit));

  // Register the de-mapped flit (TIMING: input pins -> remap -> flop)
  logic                       rx_flit_valid_q;
  logic [ucie_pkg::FLIT_W-1:0] rx_flit_q;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      rx_flit_valid_q <= 1'b0;
      rx_flit_q       <= '0;
    end else begin
      rx_flit_valid_q <= phy_rx_valid;
      rx_flit_q       <= rx_flit;
    end
  end

  ucie_retry_rx u_retry_rx (
    .clk, .rst_n, .srst(retry_srst),
    .rx_en_i(rx_en), .flit_valid(rx_flit_valid_q), .flit(rx_flit_q),
    .deliver_valid(dlv_valid), .deliver_data(dlv_data),
    .rem_ack_valid, .rem_ack_seq, .rem_nak_valid, .rem_nak_seq,
    .loc_cmd_valid, .loc_cmd, .loc_cmd_seq,
    .crc_err_o(crc_err), .seq_ahead_o(), .seq_dup_o(), .nak_sent_o(), .exp_seq_o()
  );

  ucie_rx_unpacker u_unpacker (
    .clk, .rst_n, .srst(retry_srst),
    .in_valid(dlv_valid), .in_data(dlv_data),
    .pl_valid, .pl_data, .overflow_o()
  );

  // ------------------------------------------------------------- training
  ucie_lane_trainer #(.SETTLE(TRAIN_SETTLE), .WIN(TRAIN_WIN)) u_trainer (
    .clk, .rst_n, .start_i(train_start),
    .tx_pattern_o(train_pattern),
    .rx_valid_i(phy_rx_valid && train_mode), .rx_data_i(phy_rx_data),
    .done_o(train_done), .bad_mask_o(train_mask)
  );

  // ------------------------------------------------------------- sideband
  ucie_sb_tx u_sb_tx (
    .clk, .rst_n,
    .push_a(sb_push_a), .msg_a(sb_msg_a), .push_b(sb_push_b), .msg_b(sb_msg_b),
    .sb_out(sb_tx), .busy_o(), .drop_o()
  );

  ucie_sb_rx u_sb_rx (
    .clk, .rst_n, .sb_in(sb_rx),
    .msg_valid(sb_rx_valid), .msg(sb_rx_msg), .perr_o()
  );

  // ------------------------------------------------------------- LSM
  ucie_lsm #(.RESEND(SB_RESEND), .HS_TIMEOUT(HS_TIMEOUT)) u_lsm (
    .clk, .rst_n,
    .lp_state_req, .lp_pm_req, .lp_wake_req, .lp_retrain_req, .cfg_caps,
    .sb_rx_valid, .sb_rx_msg,
    .sb_push_a, .sb_msg_a, .sb_push_b, .sb_msg_b,
    .escalate_i(escalate), .outstanding_zero_i(outstanding == 0),
    .packer_empty_i(packer_empty),
    .train_done_i(train_done), .train_mask_i(train_mask),
    .train_start_o(train_start), .train_mode_o(train_mode),
    .state_o(pl_state_sts),
    .retry_srst_o(retry_srst), .tx_en_o(tx_en), .rx_en_o(rx_en),
    .packer_accept_o(packer_accept), .retry_accept_o(retry_accept),
    .replay_start_o(replay_start),
    .tx_mask_o(tx_mask), .rx_mask_o(rx_mask),
    .retrain_cnt_o(st_retrain_cnt), .err_cause_o(st_err_cause)
  );

  assign pl_link_up = (pl_state_sts == ucie_pkg::LS_ACTIVE);

  // ------------------------------------------------------------- counters
  // (the replay event is registered first, TIMING: keeps the ACK/NAK window
  //  checks out of the 16-bit incrementer; the count lags by one cycle)
  logic replay_q;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      st_crc_err_cnt <= '0;
      st_replay_cnt  <= '0;
      replay_q       <= 1'b0;
    end else begin
      replay_q <= replay_nak || replay_tmo || replay_rtr;
      if (crc_err && st_crc_err_cnt != 16'hFFFF) st_crc_err_cnt <= st_crc_err_cnt + 1'b1;
      if (replay_q && st_replay_cnt != 16'hFFFF)
        st_replay_cnt <= st_replay_cnt + 1'b1;
    end
  end

  assign st_rx_lane_mask = rx_mask;
  assign st_tx_lane_mask = tx_mask;

endmodule
