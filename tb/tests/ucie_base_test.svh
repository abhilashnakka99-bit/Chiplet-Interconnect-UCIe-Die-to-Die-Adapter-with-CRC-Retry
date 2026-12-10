// =============================================================================
// ucie_base_test.svh  --  common test skeleton
// -----------------------------------------------------------------------------
// Every test:   reset -> body() -> drain -> scoreboard check -> PASS/FAIL
// Derived tests only override body().
// Handy helpers:
//   traffic(na, nb, min_gap, max_gap)  send na flits from A and nb from B
//   drain()                            wait until everything sent arrived
//   expect_event(die, kind, "why")     fail if an event never happened
// =============================================================================
class ucie_base_test extends uvm_test;
  `uvm_component_utils(ucie_base_test)

  ucie_env      env;
  int unsigned  max_cycles    = 2_000_000;   // watchdog
  int unsigned  drain_timeout = 200_000;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    env = ucie_env::type_id::create("env", this);
  endfunction

  task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    @(posedge env.cfg.fdi_vif[0].rst_n);
    env.ctrl.cycles(5);
    fork
      begin
        body();
        drain();
      end
      begin
        env.ctrl.cycles(max_cycles);
        `uvm_fatal("WATCHDOG", $sformatf("test did not finish in %0d cycles", max_cycles))
      end
    join_any
    disable fork;
    env.ctrl.cycles(20);
    phase.drop_objection(this);
  endtask

  // Override in each test
  virtual task body();
  endtask

  // --------------------------------------------------------------- helpers
  task traffic(int unsigned na, int unsigned nb,
               int unsigned min_gap = 0, int unsigned max_gap = 3);
    ucie_traffic_seq sa, sb;
    fork
      if (na > 0) begin
        sa = ucie_traffic_seq::type_id::create("sa");
        sa.n = na; sa.min_gap = min_gap; sa.max_gap = max_gap;
        sa.start(env.agt[0].seqr);
      end
      if (nb > 0) begin
        sb = ucie_traffic_seq::type_id::create("sb");
        sb.n = nb; sb.min_gap = min_gap; sb.max_gap = max_gap;
        sb.start(env.agt[1].seqr);
      end
    join
  endtask

  // Wait until the scoreboard has nothing outstanding.
  task drain();
    int unsigned t = 0;
    while (env.sb.pending() != 0) begin
      env.ctrl.cycles(1);
      if (++t == drain_timeout) begin
        `uvm_error("DRAIN", $sformatf("%0d payload(s) still in flight after %0d cycles",
                                      env.sb.pending(), drain_timeout))
        return;
      end
    end
  endtask

  function void expect_event(int die, ucie_link_evt::kind_e k, string why);
    if (env.lmon[die].count(k) == 0)
      `uvm_error("EXPECT", $sformatf("die %s never saw %s (%s)", die ? "B" : "A", k.name(), why))
    else
      `uvm_info("EXPECT", $sformatf("die %s: %s x%0d", die ? "B" : "A", k.name(),
                                    env.lmon[die].count(k)), UVM_LOW)
  endfunction

  function void report_phase(uvm_phase phase);
    uvm_report_server svr = uvm_report_server::get_server();
    int unsigned nerr = svr.get_severity_count(UVM_ERROR) + svr.get_severity_count(UVM_FATAL);
    for (int d = 0; d < 2; d++)
      `uvm_info("STATS", $sformatf("die %s: crc_err=%0d replays=%0d retrains=%0d rx_lane_mask=%05h tx_lane_mask=%05h",
                d ? "B" : "A", env.cfg.fdi_vif[d].st_crc_err_cnt, env.cfg.fdi_vif[d].st_replay_cnt,
                env.cfg.fdi_vif[d].st_retrain_cnt, env.cfg.fdi_vif[d].st_rx_lane_mask,
                env.cfg.fdi_vif[d].st_tx_lane_mask), UVM_NONE)
    `uvm_info("STATS", $sformatf("channel: corrupted A->B=%0d B->A=%0d, dropped A->B=%0d B->A=%0d, sideband corrupted=%0d",
              env.cfg.chan_vif.n_corrupt[0], env.cfg.chan_vif.n_corrupt[1],
              env.cfg.chan_vif.n_drop[0], env.cfg.chan_vif.n_drop[1],
              env.cfg.chan_vif.n_sb_corrupt[0] + env.cfg.chan_vif.n_sb_corrupt[1]), UVM_NONE)
    if (nerr == 0) `uvm_info("RESULT", "*** TEST PASSED ***", UVM_NONE)
    else           `uvm_info("RESULT", $sformatf("*** TEST FAILED (%0d errors) ***", nerr), UVM_NONE)
  endfunction
endclass
