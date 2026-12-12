// =============================================================================
// ucie_tests.svh  --  the test library
// -----------------------------------------------------------------------------
//  ucie_smoke_test           clean link-up + bidirectional traffic
//  ucie_crc_err_test         one-shot CRC errors in both directions -> NAK replay
//  ucie_ber_test             random bit-error rate on every flit
//  ucie_drop_test            whole flits dropped -> seq-gap NAK + replay timeout
//  ucie_retrain_test         protocol- and partner-initiated retrains mid-traffic
//  ucie_lane_repair_test     stuck lanes at bring-up and mid-traffic -> repair
//  ucie_lane_fail_test       3 dead lanes -> LINKERROR, then recovery
//  ucie_param_mismatch_test  incompatible capabilities -> LINKERROR, recovery
//  ucie_pm_test              L1 / L2 entry and exit, initiator + responder
//  ucie_sb_err_test          corrupted sideband messages during handshakes
//  ucie_stress_test          everything at once, long latency, random mix
//  ucie_cov_closure_test     directed corner cases found by coverage holes
//  ucie_corner_test          time-outs and error escalation in PM states
// =============================================================================

// -----------------------------------------------------------------------------
class ucie_smoke_test extends ucie_base_test;
  `uvm_component_utils(ucie_smoke_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    env.ctrl.link_up();
    traffic(300, 300, 0, 6);
    drain();
    // link reset: protocol layers drop lp_state_req, then bring it back
    env.ctrl.link_disable(0);
    env.ctrl.link_disable(1);
    env.ctrl.cycles(50);
    env.ctrl.link_up();
    traffic(100, 100, 0, 6);
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_crc_err_test extends ucie_base_test;
  `uvm_component_utils(ucie_crc_err_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    env.ctrl.link_up();
    fork
      traffic(500, 500, 0, 3);
      repeat (60) begin
        env.ctrl.cycles($urandom_range(250, 20));
        env.ctrl.inject_crc_error($urandom_range(1, 0));
      end
    join
    drain();
    for (int d = 0; d < 2; d++) begin
      expect_event(d, ucie_link_evt::EV_CRC_ERR,    "CRC errors were injected");
      expect_event(d, ucie_link_evt::EV_REPLAY_NAK, "NAKs must cause replays");
    end
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_ber_test extends ucie_base_test;
  `uvm_component_utils(ucie_ber_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    env.ctrl.link_up();
    env.ctrl.set_flit_err_ppm(0, 30_000);    // ~3% of transfers corrupted
    env.ctrl.set_flit_err_ppm(1, 30_000);
    traffic(800, 800, 0, 2);
    env.ctrl.clear_errors();
    drain();
    expect_event(1, ucie_link_evt::EV_SEQ_DUP, "replays deliver duplicates that must be dropped");
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_drop_test extends ucie_base_test;
  `uvm_component_utils(ucie_drop_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    env.ctrl.link_up();
    // phase 1: dense traffic -> a lost flit is noticed by the next one (seq gap)
    fork
      traffic(400, 400, 0, 2);
      repeat (40) begin
        env.ctrl.cycles($urandom_range(200, 10));
        env.ctrl.inject_data_drop($urandom_range(1, 0));   // a DATA flit, not a NOP
      end
    join
    // phase 2: sparse traffic + random drops -> lost tail flits / lost ACKs
    //          are only recovered by the replay timer
    env.ctrl.set_drop_ppm(0, 20_000);
    env.ctrl.set_drop_ppm(1, 20_000);
    traffic(150, 150, 20, 400);
    env.ctrl.clear_errors();
    drain();
    // phase 3: one lone flit per direction, dropped, then silence. Nothing
    //          follows it, so only the replay timer can recover it.
    for (int d = 0; d < 2; d++) begin
      env.ctrl.inject_data_drop(d);
      traffic(d == 0 ? 1 : 0, d == 1 ? 1 : 0);
      drain();
    end
    for (int d = 0; d < 2; d++) begin
      expect_event(d, ucie_link_evt::EV_SEQ_AHEAD,  "dropped flit must create a sequence gap");
      expect_event(d, ucie_link_evt::EV_REPLAY_TMO, "lost tail flit must time out");
    end
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_retrain_test extends ucie_base_test;
  `uvm_component_utils(ucie_retrain_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    env.ctrl.link_up();
    fork
      traffic(700, 700, 0, 3);
      begin
        for (int i = 0; i < 6; i++) begin
          env.ctrl.cycles($urandom_range(900, 300));
          case (i % 3)
            0: env.ctrl.retrain(0);                    // A asks
            1: env.ctrl.retrain(1);                    // B asks
            2: fork env.ctrl.retrain(0); env.ctrl.retrain(1); join  // both at once
          endcase
          env.ctrl.wait_both_active();
        end
      end
    join
    drain();
    expect_event(0, ucie_link_evt::EV_REPLAY_RTR, "unacked flits must be replayed after retrain");
    if (env.cfg.fdi_vif[0].st_retrain_cnt < 6)
      `uvm_error("RETRAIN", $sformatf("expected >= 6 retrains, saw %0d", env.cfg.fdi_vif[0].st_retrain_cnt))
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_lane_repair_test extends ucie_base_test;
  `uvm_component_utils(ucie_lane_repair_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  // wait for the link to leave ACTIVE (retrain started) and come back
  task wait_retrain_done();
    int unsigned t = 0;
    while (env.ctrl.both_active() && t < 20_000) begin env.ctrl.cycles(1); t++; end
    if (t == 20_000) `uvm_error("REPAIR", "dead lane did not trigger a retrain")
    env.ctrl.wait_both_active();
  endtask

  task body();
    // Dead lanes present from power-up: repaired during initial training
    env.ctrl.stick_lane(0, 3);     // A->B physical lane 3
    env.ctrl.stick_lane(1, 17);    // B->A spare lane 17
    env.ctrl.link_up();
    if (env.cfg.fdi_vif[0].st_tx_lane_mask != 18'h00008)
      `uvm_error("REPAIR", $sformatf("A TX mask %05h, expected lane 3", env.cfg.fdi_vif[0].st_tx_lane_mask))
    if (env.cfg.fdi_vif[0].st_rx_lane_mask != 18'h20000)
      `uvm_error("REPAIR", $sformatf("A RX mask %05h, expected lane 17", env.cfg.fdi_vif[0].st_rx_lane_mask))

    // Lanes die while traffic is running: CRC storm -> replays make no
    // progress -> escalation -> retrain -> lane repaired -> no data lost.
    // (Faults are injected while DATA flows: an idle NOP flit is all-zero on
    //  logical lane 0, so a stuck-at-0 there is invisible until traffic.)
    fork
      traffic(1500, 1500, 0, 2);
      begin
        env.ctrl.cycles(600);
        env.ctrl.stick_lane(0, 9);
        wait_retrain_done();
        env.ctrl.cycles(400);
        env.ctrl.stick_lane(1, 0);
        wait_retrain_done();
      end
    join
    drain();
    if (env.cfg.fdi_vif[0].st_tx_lane_mask != 18'h00208)
      `uvm_error("REPAIR", $sformatf("A TX mask %05h, expected lanes 3+9", env.cfg.fdi_vif[0].st_tx_lane_mask))
    if (env.cfg.fdi_vif[1].st_tx_lane_mask != 18'h20001)
      `uvm_error("REPAIR", $sformatf("B TX mask %05h, expected lanes 0+17", env.cfg.fdi_vif[1].st_tx_lane_mask))
    expect_event(0, ucie_link_evt::EV_ESCALATE, "dead lane must escalate to retrain");
    expect_event(1, ucie_link_evt::EV_ESCALATE, "dead lane must escalate to retrain");
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_lane_fail_test extends ucie_base_test;
  `uvm_component_utils(ucie_lane_fail_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    // 3 dead lanes but only 2 spares: the link must refuse to come up
    env.ctrl.stick_lane(0, 1);
    env.ctrl.stick_lane(0, 7);
    env.ctrl.stick_lane(0, 12);
    env.ctrl.link_enable(0);
    env.ctrl.link_enable(1);
    env.ctrl.wait_state(1, LS_LINKERROR);   // B measures 3 bad lanes
    env.ctrl.wait_state(0, LS_LINKERROR);   // A times out waiting for B
    if (env.cfg.fdi_vif[1].st_err_cause != 2'd3)
      `uvm_error("LANEFAIL", $sformatf("B error cause %0d, expected 3 (lanes)", env.cfg.fdi_vif[1].st_err_cause))

    // Board "repaired": disable, clear the fault, bring the link back
    env.ctrl.link_disable(0);
    env.ctrl.link_disable(1);
    env.ctrl.clear_stuck_lanes();
    env.ctrl.cycles(50);
    env.ctrl.link_up();
    traffic(100, 100);
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_param_mismatch_test extends ucie_base_test;
  `uvm_component_utils(ucie_param_mismatch_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    env.ctrl.set_caps(1, 8'b0000_0110);      // B: 256B + retry, but no 68B
    env.ctrl.link_enable(0);
    env.ctrl.link_enable(1);
    env.ctrl.wait_state(0, LS_LINKERROR);
    env.ctrl.wait_state(1, LS_LINKERROR);
    for (int d = 0; d < 2; d++)
      if (env.cfg.fdi_vif[d].st_err_cause != 2'd2)
        `uvm_error("PARAM", $sformatf("die %0d cause %0d, expected 2 (params)", d,
                                      env.cfg.fdi_vif[d].st_err_cause))
    env.ctrl.link_disable(0);
    env.ctrl.link_disable(1);
    env.ctrl.set_caps(1, 8'b0000_0111);
    env.ctrl.cycles(20);
    env.ctrl.link_up();
    traffic(100, 100);
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_pm_test extends ucie_base_test;
  `uvm_component_utils(ucie_pm_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  // initiator asks, waits for both dies in target state
  task enter_pm(int initiator, logic [1:0] pm);
    logic [3:0] st;
    st = (pm == PM_L1) ? LS_L1 : LS_L2;
    env.ctrl.pm_request(initiator, pm);
    env.ctrl.wait_state(0, st);
    env.ctrl.wait_state(1, st);
    env.ctrl.pm_request(initiator, PM_NONE);
    `uvm_info("PM", $sformatf("both dies in %s (initiator %s)", pm == PM_L1 ? "L1" : "L2",
                              initiator ? "B" : "A"), UVM_LOW)
  endtask

  task body();
    env.ctrl.link_up();
    traffic(100, 100);
    drain();

    // 1) A -> L1, B wakes the link
    enter_pm(0, PM_L1);
    env.ctrl.cycles(200);
    env.ctrl.wake(1);
    env.ctrl.wait_both_active();
    traffic(80, 80);

    // 2) B -> L1 while traffic is still flowing (drain logic must flush)
    fork
      traffic(150, 150, 0, 2);
      begin
        env.ctrl.cycles(200);
        enter_pm(1, PM_L1);
        env.ctrl.cycles(100);
        env.ctrl.wake(0);
        env.ctrl.wait_both_active();
      end
    join
    drain();

    // 3) both dies request L1 at the same time
    fork
      env.ctrl.pm_request(0, PM_L1);
      env.ctrl.pm_request(1, PM_L1);
    join
    env.ctrl.wait_state(0, LS_L1);
    env.ctrl.wait_state(1, LS_L1);
    env.ctrl.pm_request(0, PM_NONE);
    env.ctrl.pm_request(1, PM_NONE);
    env.ctrl.wake(0);
    env.ctrl.wait_both_active();
    traffic(50, 50);
    drain();

    // 4) A -> L2; A re-initialises (L2 -> RESET -> SBINIT), B is woken
    //    remotely by A's parameter exchange (L2 -> SBINIT)
    enter_pm(0, PM_L2);
    env.ctrl.cycles(100);
    env.ctrl.link_disable(0);
    env.ctrl.link_enable(0);
    env.ctrl.wait_both_active();
    traffic(80, 80);
    drain();

    // 5) B -> L2 and B re-initialises
    enter_pm(1, PM_L2);
    env.ctrl.link_disable(1);
    env.ctrl.link_enable(1);
    env.ctrl.wait_both_active();
    traffic(80, 80);
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_sb_err_test extends ucie_base_test;
  `uvm_component_utils(ucie_sb_err_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task sb_noise(int unsigned n);
    repeat (n) begin
      env.ctrl.cycles($urandom_range(300, 40));
      env.ctrl.corrupt_sideband($urandom_range(1, 0));
    end
  endtask

  task body();
    fork
      env.ctrl.link_up();
      sb_noise(10);
    join
    fork
      traffic(300, 300);
      begin
        env.ctrl.cycles(500);
        fork
          env.ctrl.retrain(0);
          sb_noise(6);
        join
        env.ctrl.wait_both_active();
        // PM handshake with a corrupted request
        env.ctrl.cycles(300);
      end
    join
    drain();
    env.ctrl.pm_request(0, PM_L1);
    env.ctrl.cycles(250);
    env.ctrl.corrupt_sideband(0);
    env.ctrl.wait_state(1, LS_L1);
    env.ctrl.wait_state(0, LS_L1);
    env.ctrl.pm_request(0, PM_NONE);
    env.ctrl.wake(0);
    env.ctrl.wait_both_active();
    traffic(50, 50);
    expect_event(0, ucie_link_evt::EV_SB_PERR, "corrupted sideband frames must be rejected");
  endtask
endclass

// -----------------------------------------------------------------------------
class ucie_stress_test extends ucie_base_test;
  `uvm_component_utils(ucie_stress_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    int unsigned seed_steps = 25;
    max_cycles = 4_000_000;
    env.ctrl.set_latency(24);                  // long channel -> full replay window
    env.ctrl.link_up();
    env.ctrl.set_flit_err_ppm(0, 8_000);
    env.ctrl.set_flit_err_ppm(1, 8_000);
    env.ctrl.set_drop_ppm(0, 2_000);
    env.ctrl.set_drop_ppm(1, 2_000);
    fork
      traffic(2500, 2500, 0, 1);
      begin
        for (int i = 0; i < seed_steps; i++) begin
          env.ctrl.cycles($urandom_range(1500, 300));
          case ($urandom_range(5, 0))
            0: env.ctrl.retrain($urandom_range(1, 0));
            1: env.ctrl.corrupt_sideband($urandom_range(1, 0));
            2: repeat (4) env.ctrl.inject_crc_error($urandom_range(1, 0));
            3: env.ctrl.inject_drop($urandom_range(1, 0));
            4: if (i == 10) env.ctrl.stick_lane($urandom_range(1, 0), $urandom_range(15, 0));
            5: begin  // L1 round trip in the middle of traffic
                 int unsigned who = $urandom_range(1, 0);
                 env.ctrl.pm_request(who, PM_L1);
                 env.ctrl.wait_state(who, LS_L1, 200_000);
                 env.ctrl.pm_request(who, PM_NONE);
                 env.ctrl.cycles(50);
                 env.ctrl.wake(1 - who);
               end
          endcase
          env.ctrl.wait_both_active(200_000);
        end
      end
    join
    env.ctrl.clear_errors();
    drain();
  endtask
endclass

// -----------------------------------------------------------------------------
// Coverage closure: directed scenarios for bins the random tests missed.
// -----------------------------------------------------------------------------
class ucie_cov_closure_test extends ucie_base_test;
  `uvm_component_utils(ucie_cov_closure_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    env.ctrl.link_up();

    // Hole 1: replay TIMEOUT with 8-15 flits outstanding.
    // Black-hole the return path (B->A) so A never sees ACKs, while A sends
    // a flit every ~16 cycles: ~14 flits pile up before the timer expires.
    env.ctrl.set_drop_ppm(1, 1_000_000);
    traffic(16, 0, 14, 18);
    env.ctrl.cycles(300);
    env.ctrl.set_drop_ppm(1, 0);
    drain();

    // Note: B's ACKs were black-holed, so A still holds the (delivered)
    // flits as outstanding until its replay timer fires and B re-ACKs the
    // duplicates. Wait for that before the next step.
    env.ctrl.wait_tx_idle(0);

    // Hole 2: replay after RETRAIN with exactly one flit outstanding.
    env.ctrl.set_drop_ppm(1, 1_000_000);
    traffic(1, 0);
    env.ctrl.cycles(60);
    env.ctrl.set_drop_ppm(1, 0);
    env.ctrl.retrain(0);
    env.ctrl.wait_both_active();
    drain();

    // Replay timeout with the window completely full: A stalls at 16
    // outstanding flits until the return path is restored.
    env.ctrl.set_drop_ppm(1, 1_000_000);
    fork
      traffic(20, 0, 0, 0);
      begin
        env.ctrl.cycles(400);          // < 4 timeouts: no escalation
        env.ctrl.set_drop_ppm(1, 0);
      end
    join
    drain();
    expect_event(0, ucie_link_evt::EV_REPLAY_TMO, "black-holed ACKs must time out");
    expect_event(0, ucie_link_evt::EV_REPLAY_RTR, "retrain must replay the unacked flit");
  endtask
endclass

// -----------------------------------------------------------------------------
// Defensive paths found by code coverage: handshake time-outs, aborting a PM
// request, and a lane dying while the link is draining for low power.
// -----------------------------------------------------------------------------
class ucie_corner_test extends ucie_base_test;
  `uvm_component_utils(ucie_corner_test)
  function new(string name, uvm_component parent); super.new(name, parent); endfunction

  task body();
    // 1) Partner never powers up: SBINIT handshake times out -> LINKERROR
    env.ctrl.link_enable(0);
    env.ctrl.wait_state(0, LS_LINKERROR, 40_000);
    if (env.cfg.fdi_vif[0].st_err_cause != 2'd1)
      `uvm_error("CORNER", "expected time-out error cause")
    env.ctrl.link_disable(0);
    env.ctrl.link_up();
    traffic(50, 50);
    drain();

    // 2) PM request whose responses are lost for longer than the handshake
    //    time-out: A aborts back to ACTIVE, retries, and finally gets to L1.
    env.ctrl.pm_request(0, PM_L1);
    env.ctrl.wait_state(0, LS_PM_WAIT);
    env.ctrl.sb_blackhole(1, 22_000);
    env.ctrl.wait_state(0, LS_L1, 50_000);
    env.ctrl.wait_state(1, LS_L1);
    env.ctrl.pm_request(0, PM_NONE);
    env.ctrl.wake(1);
    env.ctrl.wait_both_active();

    // 3) A lane dies while A is draining for L1: the drain cannot finish
    //    (ACKs are corrupted), replays escalate to a retrain, the lane is
    //    repaired, and the PM request then completes.
    fork
      traffic(300, 300, 0, 1);
      begin
        env.ctrl.cycles(150);
        env.ctrl.stick_lane(1, 5);
        env.ctrl.pm_request(0, PM_L1);
      end
    join_any
    env.ctrl.wait_state(0, LS_L1, 100_000);
    env.ctrl.wait_state(1, LS_L1);
    env.ctrl.pm_request(0, PM_NONE);
    env.ctrl.wake(0);
    wait fork;                                // rest of the traffic flows
    drain();

    // 4) Both sides ask for L1 while traffic is still draining
    fork
      traffic(200, 200, 0, 0);
      begin
        env.ctrl.cycles(100);
        fork
          env.ctrl.pm_request(0, PM_L1);
          begin env.ctrl.cycles(3); env.ctrl.pm_request(1, PM_L1); end
        join
      end
    join_any
    env.ctrl.wait_state(0, LS_L1, 50_000);
    env.ctrl.wait_state(1, LS_L1, 50_000);
    env.ctrl.pm_request(0, PM_NONE);
    env.ctrl.pm_request(1, PM_NONE);
    env.ctrl.wake(1);
    wait fork;
  endtask
endclass
