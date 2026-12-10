// =============================================================================
// ucie_link_monitor.svh  --  watches adapter-internal events of one die
// -----------------------------------------------------------------------------
// Converts single-cycle pulses on ucie_evt_if (CRC error, replay, state
// change, sideband message...) into ucie_link_evt transactions. The coverage
// collector subscribes to them. It also keeps simple statistics that tests
// can query (e.g. "did a retrain happen?").
// =============================================================================
class ucie_link_monitor extends uvm_monitor;
  `uvm_component_utils(ucie_link_monitor)

  virtual ucie_evt_if vif;
  int unsigned        die;

  uvm_analysis_port #(ucie_link_evt) ap;

  // statistics (read by tests)
  int unsigned n_state_visits [16];
  int unsigned n_kind [ucie_link_evt::kind_e];

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void send(ucie_link_evt::kind_e k, logic [3:0] from_s = 0, logic [3:0] to_s = 0);
    ucie_link_evt e = ucie_link_evt::type_id::create("e");
    e.kind         = k;
    e.die          = die;
    e.from_state   = from_s;
    e.to_state     = to_s;
    e.outstanding  = vif.outstanding;
    e.sb_op        = vif.sb_rx_op;
    e.mask         = vif.train_mask;
    e.pm_type      = vif.pm_type;
    e.pm_responder = vif.pm_resp_role;
    e.err_cause    = vif.err_cause;
    if (n_kind.exists(k)) n_kind[k]++; else n_kind[k] = 1;
    ap.write(e);
  endfunction

  task run_phase(uvm_phase phase);
    logic [3:0] prev_state;
    prev_state = 0;
    forever begin
      @(posedge vif.clk);
      if (!vif.rst_n) continue;
      if (vif.state != prev_state) begin
        n_state_visits[vif.state]++;
        send(ucie_link_evt::EV_STATE, prev_state, vif.state);
        if (vif.state == 4'd8 || vif.state == 4'd9)   // L1 / L2
          send(ucie_link_evt::EV_PM_ENTRY, prev_state, vif.state);
        `uvm_info("LINK", $sformatf("die %s: state %s -> %s", die ? "B" : "A",
                  state_name(prev_state), state_name(vif.state)), UVM_MEDIUM)
        prev_state = vif.state;
      end
      if (vif.crc_err)     send(ucie_link_evt::EV_CRC_ERR);
      if (vif.seq_ahead)   send(ucie_link_evt::EV_SEQ_AHEAD);
      if (vif.seq_dup)     send(ucie_link_evt::EV_SEQ_DUP);
      if (vif.nak_sent)    send(ucie_link_evt::EV_NAK_SENT);
      if (vif.replay_nak)  send(ucie_link_evt::EV_REPLAY_NAK);
      if (vif.replay_tmo)  send(ucie_link_evt::EV_REPLAY_TMO);
      if (vif.replay_rtr)  send(ucie_link_evt::EV_REPLAY_RTR);
      if (vif.escalate)    send(ucie_link_evt::EV_ESCALATE);
      if (vif.sent_new)    send(ucie_link_evt::EV_SEND_NEW);
      if (vif.sb_rx_valid) send(ucie_link_evt::EV_SB_RX);
      if (vif.sb_perr)     send(ucie_link_evt::EV_SB_PERR);
      if (vif.sb_drop)     send(ucie_link_evt::EV_SB_DROP);
      if (vif.train_done)  send(ucie_link_evt::EV_TRAIN_DONE);
    end
  endtask

  function int unsigned count(ucie_link_evt::kind_e k);
    return n_kind.exists(k) ? n_kind[k] : 0;
  endfunction

  static function string state_name(logic [3:0] s);
    case (s)
      4'd0:  return "RESET";
      4'd1:  return "SBINIT";
      4'd2:  return "LANE_TRAIN";
      4'd3:  return "LINKINIT";
      4'd4:  return "ACTIVE";
      4'd5:  return "RETRAIN";
      4'd6:  return "PM_DRAIN";
      4'd7:  return "PM_WAIT";
      4'd8:  return "L1";
      4'd9:  return "L2";
      4'd10: return "LINKERROR";
      default: return $sformatf("?%0d", s);
    endcase
  endfunction
endclass
