// =============================================================================
// tb_top.sv  --  testbench top module
// -----------------------------------------------------------------------------
//   die A adapter  <==>  behavioral PHY/channel  <==>  die B adapter
//        ^                       ^                          ^
//   fdi_if[A]/evt_if[A]       chan_if                 fdi_if[B]/evt_if[B]
//        \______________________ UVM env _________________/
// =============================================================================
`timescale 1ns/1ps

module tb_top;
  import uvm_pkg::*;
  import ucie_pkg::*;
  import ucie_tb_pkg::*;

  // ------------------------------------------------------------ clock/reset
  logic clk = 1'b0;
  logic rst_n = 1'b0;
  always #1 clk = ~clk;                 // 500 MHz adapter clock (2 ns)

  // ------------------------------------------------------------ interfaces
  ucie_fdi_if  fdi_a (clk, rst_n);
  ucie_fdi_if  fdi_b (clk, rst_n);
  ucie_evt_if  evt_a (clk, rst_n);
  ucie_evt_if  evt_b (clk, rst_n);
  ucie_chan_if chan  (clk);

  // ------------------------------------------------------------ mainband/sb
  logic             a_tx_valid, b_tx_valid, a_rx_valid, b_rx_valid;
  logic [PHY_W-1:0] a_tx_data,  b_tx_data,  a_rx_data,  b_rx_data;
  logic             a_sb_tx, b_sb_tx, a_sb_rx, b_sb_rx;

  // ------------------------------------------------------------ DUTs
`define UCIE_DUT(NAME, FDI, TXV, TXD, RXV, RXD, SBT, SBR)                     \
  ucie_d2d_adapter NAME (                                                     \
    .clk(clk), .rst_n(rst_n),                                                 \
    .lp_valid(FDI.lp_valid), .lp_data(FDI.lp_data), .pl_trdy(FDI.pl_trdy),    \
    .pl_valid(FDI.pl_valid), .pl_data(FDI.pl_data),                           \
    .lp_state_req(FDI.lp_state_req), .lp_pm_req(FDI.lp_pm_req),               \
    .lp_wake_req(FDI.lp_wake_req), .lp_retrain_req(FDI.lp_retrain_req),       \
    .cfg_caps(FDI.cfg_caps),                                                  \
    .pl_state_sts(FDI.pl_state_sts), .pl_link_up(FDI.pl_link_up),             \
    .phy_tx_valid(TXV), .phy_tx_data(TXD),                                    \
    .phy_rx_valid(RXV), .phy_rx_data(RXD),                                    \
    .sb_tx(SBT), .sb_rx(SBR),                                                 \
    .st_crc_err_cnt(FDI.st_crc_err_cnt), .st_replay_cnt(FDI.st_replay_cnt),   \
    .st_retrain_cnt(FDI.st_retrain_cnt),                                      \
    .st_rx_lane_mask(FDI.st_rx_lane_mask), .st_tx_lane_mask(FDI.st_tx_lane_mask), \
    .st_err_cause(FDI.st_err_cause));

  `UCIE_DUT(dut_a, fdi_a, a_tx_valid, a_tx_data, a_rx_valid, a_rx_data, a_sb_tx, a_sb_rx)
  `UCIE_DUT(dut_b, fdi_b, b_tx_valid, b_tx_data, b_rx_valid, b_rx_data, b_sb_tx, b_sb_rx)

  ucie_phy_channel u_chan (
    .clk(clk), .rst_n(rst_n),
    .a_tx_valid(a_tx_valid), .a_tx_data(a_tx_data), .a_rx_valid(a_rx_valid), .a_rx_data(a_rx_data),
    .a_sb_tx(a_sb_tx), .a_sb_rx(a_sb_rx),
    .b_tx_valid(b_tx_valid), .b_tx_data(b_tx_data), .b_rx_valid(b_rx_valid), .b_rx_data(b_rx_data),
    .b_sb_tx(b_sb_tx), .b_sb_rx(b_sb_rx),
    .cif(chan));

  // ------------------------------------------------------------ event taps
  // Hierarchical references into the DUT feed the link monitors.
`define UCIE_EVT(EVT, DUT)                                                    \
  assign EVT.state        = DUT.pl_state_sts;                                 \
  assign EVT.crc_err      = DUT.u_retry_rx.crc_err_o;                         \
  assign EVT.seq_ahead    = DUT.u_retry_rx.seq_ahead_o;                       \
  assign EVT.seq_dup      = DUT.u_retry_rx.seq_dup_o;                         \
  assign EVT.nak_sent     = DUT.u_retry_rx.nak_sent_o;                        \
  assign EVT.replay_nak   = DUT.u_retry_tx.replay_nak_o;                      \
  assign EVT.replay_tmo   = DUT.u_retry_tx.replay_tmo_o;                      \
  assign EVT.replay_rtr   = DUT.u_retry_tx.replay_rtr_o;                      \
  assign EVT.escalate     = DUT.u_retry_tx.escalate_o;                        \
  assign EVT.sent_new     = DUT.u_retry_tx.sent_new_o;                        \
  assign EVT.outstanding  = DUT.u_retry_tx.outstanding_o;                     \
  assign EVT.sb_rx_valid  = DUT.u_sb_rx.msg_valid;                            \
  assign EVT.sb_rx_op     = DUT.u_sb_rx.msg[7:0];                             \
  assign EVT.sb_perr      = DUT.u_sb_rx.perr_o;                               \
  assign EVT.sb_drop      = DUT.u_sb_tx.drop_o;                               \
  assign EVT.train_done   = (DUT.u_lsm.state_q == LS_LANE_TRAIN) &&           \
                            DUT.u_lsm.train_done_i && !DUT.u_lsm.train_done_q; \
  assign EVT.train_mask   = DUT.u_trainer.bad_mask_o;                         \
  assign EVT.pm_type      = DUT.u_lsm.pm_type;                                \
  assign EVT.pm_resp_role = DUT.u_lsm.pm_resp_role;                           \
  assign EVT.err_cause    = DUT.st_err_cause;

  `UCIE_EVT(evt_a, dut_a)
  `UCIE_EVT(evt_b, dut_b)

  // ------------------------------------------------------------ initial values
  initial begin
    for (int d = 0; d < 2; d++) begin
      chan.flit_err_ppm[d] = 0;  chan.drop_ppm[d]    = 0;
      chan.inject_crc[d]   = 0;  chan.inject_drop[d] = 0;  chan.drop_data[d] = 0;
      chan.stuck_mask[d]   = '0; chan.sb_corrupt[d]  = 0;
      chan.n_corrupt[d]    = 0;  chan.n_drop[d]      = 0;  chan.n_sb_corrupt[d] = 0;
    end
    chan.latency = 4;
    fdi_a.lp_state_req = 0; fdi_a.lp_pm_req = PM_NONE; fdi_a.lp_wake_req = 0;
    fdi_a.lp_retrain_req = 0; fdi_a.cfg_caps = 8'b0000_0111;
    fdi_b.lp_state_req = 0; fdi_b.lp_pm_req = PM_NONE; fdi_b.lp_wake_req = 0;
    fdi_b.lp_retrain_req = 0; fdi_b.cfg_caps = 8'b0000_0111;
    repeat (10) @(posedge clk);
    rst_n = 1'b1;
  end

  // ------------------------------------------------------------ UVM start
  initial begin
    ucie_env_cfg cfg;
    cfg = new("cfg");
    cfg.fdi_vif[0] = fdi_a;  cfg.fdi_vif[1] = fdi_b;
    cfg.evt_vif[0] = evt_a;  cfg.evt_vif[1] = evt_b;
    cfg.chan_vif   = chan;
    uvm_config_db#(ucie_env_cfg)::set(null, "uvm_test_top.env", "cfg", cfg);
    run_test();
  end

  // ------------------------------------------------------------ waveforms
  initial begin
    if ($test$plusargs("WAVES")) begin
      $dumpfile("waves.vcd");
      $dumpvars(0, tb_top);
    end
  end
endmodule

// ------------------------------------------------------------ SVA binding
bind ucie_retry_tx ucie_retry_tx_sva #(.DEPTH(DEPTH)) u_sva (
  .clk(clk), .rst_n(rst_n), .srst(srst), .tx_en_i(tx_en_i), .outstanding(outstanding),
  .flit_valid(flit_valid), .flit_type(flit[15:14]), .pay_ready(pay_ready),
  .sent_new_o(sent_new_o), .tx_seq(tx_seq), .replaying(replaying),
  .replay_nak_o(replay_nak_o), .replay_tmo_o(replay_tmo_o), .escalate_o(escalate_o));

bind ucie_retry_rx ucie_retry_rx_sva u_sva (
  .clk(clk), .rst_n(rst_n), .srst(srst), .v(v), .crc_ok(crc_ok), .in_order(in_order),
  .deliver_valid(deliver_valid), .exp_seq(exp_seq), .nak_sent_o(nak_sent_o),
  .nak_sched(nak_sched), .rem_ack_valid(rem_ack_valid), .rem_nak_valid(rem_nak_valid));

bind ucie_lsm ucie_lsm_sva u_sva (
  .clk(clk), .rst_n(rst_n), .state_q(state_q), .lp_state_req(lp_state_req),
  .tx_en_o(tx_en_o), .sb_push_b(sb_push_b), .tx_mask_o(tx_mask_o), .rx_mask_o(rx_mask_o));

bind ucie_d2d_adapter ucie_fdi_sva u_fdi_sva (
  .clk(clk), .rst_n(rst_n), .lp_valid(lp_valid), .lp_data(lp_data), .pl_trdy(pl_trdy),
  .pl_valid(pl_valid), .pl_state_sts(pl_state_sts),
  .unpacker_overflow(u_unpacker.overflow_o), .phy_tx_valid(phy_tx_valid));
