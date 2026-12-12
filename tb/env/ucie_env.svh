// =============================================================================
// ucie_env.svh  --  environment + link/channel controller
// =============================================================================

// -----------------------------------------------------------------------------
// Configuration object: carries the virtual interfaces from tb_top
// -----------------------------------------------------------------------------
class ucie_env_cfg extends uvm_object;
  `uvm_object_utils(ucie_env_cfg)
  virtual ucie_fdi_if  fdi_vif [2];   // [0]=die A, [1]=die B
  virtual ucie_evt_if  evt_vif [2];
  virtual ucie_chan_if chan_vif;
  function new(string name = "ucie_env_cfg");
    super.new(name);
  endfunction
endclass

// -----------------------------------------------------------------------------
// Controller: all the "knobs" a test turns, as easy-to-read tasks.
//   * link control on each die (bring up, retrain, L1/L2, wake, disable)
//   * error injection in the channel (CRC errors, drops, stuck lanes, ...)
// Index convention: die 0 = A, die 1 = B; dir 0 = A->B, dir 1 = B->A.
// -----------------------------------------------------------------------------
class ucie_ctrl extends uvm_component;
  `uvm_component_utils(ucie_ctrl)

  ucie_env_cfg cfg;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  // ---------------------------------------------------------------- time
  task cycles(int unsigned n);
    repeat (n) @(posedge cfg.chan_vif.clk);
  endtask

  // ---------------------------------------------------------------- link
  function logic [3:0] state(int die);
    return cfg.fdi_vif[die].pl_state_sts;
  endfunction

  function bit both_active();
    return cfg.fdi_vif[0].pl_link_up && cfg.fdi_vif[1].pl_link_up;
  endfunction

  // Wait until die reaches state s (or time out with an error).
  task wait_state(int die, logic [3:0] s, int unsigned timeout = 50_000);
    int unsigned t = 0;
    while (state(die) != s) begin
      cycles(1);
      if (++t == timeout) begin
        `uvm_error("CTRL", $sformatf("die %0d: timeout waiting for state %s (now %s)", die,
                   ucie_link_monitor::state_name(s), ucie_link_monitor::state_name(state(die))))
        return;
      end
    end
  endtask

  task wait_both_active(int unsigned timeout = 50_000);
    int unsigned t = 0;
    while (!both_active()) begin
      cycles(1);
      if (++t == timeout) begin
        `uvm_error("CTRL", $sformatf("timeout waiting for link up (A=%s B=%s)",
                   ucie_link_monitor::state_name(state(0)), ucie_link_monitor::state_name(state(1))))
        return;
      end
    end
  endtask

  // All control pins are written with blocking assignments on the FALLING
  // clock edge: the DUT samples on the rising edge, so there is no race.
  task drive_state_req(int die, bit v);
    @(negedge cfg.chan_vif.clk);
    if (die == 0) cfg.fdi_vif[0].lp_state_req = v; else cfg.fdi_vif[1].lp_state_req = v;
  endtask

  task link_up(int unsigned skew = 0);
    drive_state_req(0, 1);
    cycles(skew);
    drive_state_req(1, 1);
    wait_both_active();
    `uvm_info("CTRL", "link is ACTIVE on both dies", UVM_LOW)
  endtask

  task link_disable(int die);
    drive_state_req(die, 0);
    cycles(2);
  endtask

  task link_enable(int die);
    drive_state_req(die, 1);
  endtask

  task retrain(int die);
    @(negedge cfg.chan_vif.clk);
    if (die == 0) cfg.fdi_vif[0].lp_retrain_req = 1; else cfg.fdi_vif[1].lp_retrain_req = 1;
    @(negedge cfg.chan_vif.clk);
    if (die == 0) cfg.fdi_vif[0].lp_retrain_req = 0; else cfg.fdi_vif[1].lp_retrain_req = 0;
    `uvm_info("CTRL", $sformatf("die %s: protocol layer requested retrain", die ? "B" : "A"), UVM_LOW)
  endtask

  task pm_request(int die, logic [1:0] pm);
    @(negedge cfg.chan_vif.clk);
    if (die == 0) cfg.fdi_vif[0].lp_pm_req = pm; else cfg.fdi_vif[1].lp_pm_req = pm;
  endtask

  task wake(int die);
    @(negedge cfg.chan_vif.clk);
    if (die == 0) cfg.fdi_vif[0].lp_wake_req = 1; else cfg.fdi_vif[1].lp_wake_req = 1;
    @(negedge cfg.chan_vif.clk);
    if (die == 0) cfg.fdi_vif[0].lp_wake_req = 0; else cfg.fdi_vif[1].lp_wake_req = 0;
  endtask

  task set_caps(int die, logic [7:0] caps);
    @(negedge cfg.chan_vif.clk);
    if (die == 0) cfg.fdi_vif[0].cfg_caps = caps; else cfg.fdi_vif[1].cfg_caps = caps;
  endtask

  // Wait until a die's replay buffer is empty (everything ACKed).
  task wait_tx_idle(int die, int unsigned timeout = 20_000);
    int unsigned t = 0;
    while (cfg.evt_vif[die].outstanding != 0) begin
      cycles(1);
      if (++t == timeout) begin
        `uvm_error("CTRL", $sformatf("die %0d: replay buffer never emptied", die))
        return;
      end
    end
  endtask

  // ---------------------------------------------------------------- errors
  task inject_crc_error(int dir);  cfg.chan_vif.inject_crc[dir]  = 1; endtask
  task inject_drop(int dir);       cfg.chan_vif.inject_drop[dir] = 1; endtask
  // drop the next DATA flit (not an idle NOP); needs no lane repair active
  task inject_data_drop(int dir);  cfg.chan_vif.drop_data[dir]   = 1; endtask
  task corrupt_sideband(int dir);  cfg.chan_vif.sb_corrupt[dir]  = 1; endtask

  // Corrupt EVERY sideband frame in one direction for n cycles.
  task sb_blackhole(int dir, int unsigned n);
    repeat (n) begin
      cfg.chan_vif.sb_corrupt[dir] = 1;
      cycles(1);
    end
    cfg.chan_vif.sb_corrupt[dir] = 0;
  endtask

  task set_flit_err_ppm(int dir, int unsigned ppm); cfg.chan_vif.flit_err_ppm[dir] = ppm; endtask
  task set_drop_ppm(int dir, int unsigned ppm);     cfg.chan_vif.drop_ppm[dir]     = ppm; endtask
  task set_latency(int unsigned lat);               cfg.chan_vif.latency           = lat; endtask

  task stick_lane(int dir, int lane);
    cfg.chan_vif.stuck_mask[dir][lane] = 1'b1;
    `uvm_info("CTRL", $sformatf("dir %s: physical lane %0d now stuck-at-0",
                                dir ? "B->A" : "A->B", lane), UVM_LOW)
  endtask

  task clear_errors();
    for (int d = 0; d < 2; d++) begin
      cfg.chan_vif.flit_err_ppm[d] = 0;
      cfg.chan_vif.drop_ppm[d]     = 0;
      cfg.chan_vif.inject_crc[d]   = 0;
      cfg.chan_vif.inject_drop[d]  = 0;
      cfg.chan_vif.drop_data[d]    = 0;
      cfg.chan_vif.sb_corrupt[d]   = 0;
    end
  endtask

  task clear_stuck_lanes();
    cfg.chan_vif.stuck_mask[0] = '0;
    cfg.chan_vif.stuck_mask[1] = '0;
  endtask
endclass

// -----------------------------------------------------------------------------
// Environment
// -----------------------------------------------------------------------------
class ucie_env extends uvm_env;
  `uvm_component_utils(ucie_env)

  ucie_env_cfg      cfg;
  ucie_fdi_agent    agt  [2];
  ucie_link_monitor lmon [2];
  ucie_scoreboard   sb;
  ucie_coverage     cov;
  ucie_ctrl         ctrl;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(ucie_env_cfg)::get(this, "", "cfg", cfg))
      `uvm_fatal("ENV", "no ucie_env_cfg in config_db")
    for (int d = 0; d < 2; d++) begin
      agt[d]  = ucie_fdi_agent::type_id::create(d ? "agt_b" : "agt_a", this);
      lmon[d] = ucie_link_monitor::type_id::create(d ? "lmon_b" : "lmon_a", this);
      // set before the agent's own build/connect phases run (top-down build)
      agt[d].vif  = cfg.fdi_vif[d];
      agt[d].die  = d;
      lmon[d].vif = cfg.evt_vif[d];
      lmon[d].die = d;
    end
    sb   = ucie_scoreboard::type_id::create("sb", this);
    cov  = ucie_coverage::type_id::create("cov", this);
    ctrl = ucie_ctrl::type_id::create("ctrl", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    for (int d = 0; d < 2; d++) begin
      lmon[d].ap.connect(cov.link_imp);
      agt[d].mon.ap_tx.connect(cov.traffic_imp);
    end
    agt[0].mon.ap_tx.connect(sb.a_tx_imp);
    agt[0].mon.ap_rx.connect(sb.a_rx_imp);
    agt[1].mon.ap_tx.connect(sb.b_tx_imp);
    agt[1].mon.ap_rx.connect(sb.b_rx_imp);
    ctrl.cfg = cfg;
  endfunction
endclass
