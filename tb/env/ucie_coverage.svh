// =============================================================================
// ucie_coverage.svh  --  functional coverage
// -----------------------------------------------------------------------------
// Functional coverage answers: "did the tests actually exercise the things we
// care about?"  (Every link state? Every kind of replay? Lane repair at the
// edges? Both L1 and L2, as initiator and responder? ...)
//
// Two implementations of the SAME coverage model live here:
//
//  1. SystemVerilog covergroups -- the industry-standard way. Commercial
//     simulators (Questa / VCS / Xcelium) collect and merge these into
//     their coverage databases (UCDB / VDB / UCD).
//
//  2. A small portable "bin counter" (ucie_cov_group). Open-source Verilator
//     does not support covergroups yet, so this keeps coverage measurable on
//     free tools. Each test writes its hits to cov/<test>.cov and
//     scripts/cov_merge.py merges them into the regression coverage report.
//
// Both are fed from the same write_*() functions, so they always agree.
// =============================================================================

// -----------------------------------------------------------------------------
// Portable coverage group: named bins with hit counters
// -----------------------------------------------------------------------------
class ucie_cov_group;
  string       name;
  string       bin_names[$];     // keeps declaration order for the report
  int unsigned hits[string];

  function new(string n);
    name = n;
  endfunction

  function void add(string b);
    if (!hits.exists(b)) begin
      hits[b] = 0;
      bin_names.push_back(b);
    end
  endfunction

  function void hit(string b);
    if (hits.exists(b)) hits[b]++;      // values outside the model are ignored
  endfunction

  function int unsigned n_covered();
    int unsigned n = 0;
    foreach (bin_names[i]) if (hits[bin_names[i]] > 0) n++;
    return n;
  endfunction

  function real pct();
    return (bin_names.size() == 0) ? 100.0 : 100.0 * n_covered() / bin_names.size();
  endfunction
endclass

`uvm_analysis_imp_decl(_link)
`uvm_analysis_imp_decl(_traffic)

class ucie_coverage extends uvm_component;
  `uvm_component_utils(ucie_coverage)

  uvm_analysis_imp_link    #(ucie_link_evt,  ucie_coverage) link_imp;
  uvm_analysis_imp_traffic #(ucie_flit_item, ucie_coverage) traffic_imp;

  ucie_cov_group groups[$];
  ucie_cov_group g_state, g_trans, g_retry, g_replay_depth, g_window,
                 g_lanes_n, g_lanes_pos, g_sb, g_pm, g_rtr_cause, g_err, g_traffic;

  bit          escalated   [2];   // per die: escalation seen, retrain pending
  int unsigned n_bad_lanes [2];

`ifndef VERILATOR
  // ===========================================================================
  // Covergroups (commercial simulators)
  // ===========================================================================
  covergroup cg_state with function sample(bit [3:0] from_s, bit [3:0] to_s);
    option.per_instance = 1;
    cp_state: coverpoint to_s {
      bins reset = {0}; bins sbinit = {1}; bins lane_train = {2}; bins linkinit = {3};
      bins active = {4}; bins retrain = {5}; bins pm_drain = {6}; bins pm_wait = {7};
      bins l1 = {8}; bins l2 = {9}; bins linkerror = {10};
    }
    cp_trans: coverpoint {from_s, to_s} {
      bins reset_sbinit        = {8'h01};
      bins sbinit_train        = {8'h12};
      bins train_linkinit      = {8'h23};
      bins linkinit_active     = {8'h34};
      bins active_retrain      = {8'h45};
      bins active_train_remote = {8'h42};
      bins retrain_train       = {8'h52};
      bins active_pmdrain      = {8'h46};
      bins pmdrain_pmwait      = {8'h67};
      bins pmdrain_l1_resp     = {8'h68};
      bins pmwait_l1_init      = {8'h78};
      bins pmdrain_l2_resp     = {8'h69};
      bins pmwait_l2_init      = {8'h79};
      bins l1_retrain_wake     = {8'h85};
      bins l1_train_remote     = {8'h82};
      bins l2_sbinit_wake      = {8'h91};
      bins sbinit_linkerror    = {8'h1A};
      bins train_linkerror     = {8'h2A};
      bins linkerror_reset     = {8'hA0};
      bins active_reset        = {8'h40};
      bins l2_reset            = {8'h90};
    }
  endgroup

  covergroup cg_retry with function sample(int kind, int unsigned outst);
    option.per_instance = 1;
    cp_kind: coverpoint kind {
      bins crc_err    = {ucie_link_evt::EV_CRC_ERR};
      bins seq_ahead  = {ucie_link_evt::EV_SEQ_AHEAD};
      bins seq_dup    = {ucie_link_evt::EV_SEQ_DUP};
      bins nak_sent   = {ucie_link_evt::EV_NAK_SENT};
      bins replay_nak = {ucie_link_evt::EV_REPLAY_NAK};
      bins replay_tmo = {ucie_link_evt::EV_REPLAY_TMO};
      bins replay_rtr = {ucie_link_evt::EV_REPLAY_RTR};
      bins escalate   = {ucie_link_evt::EV_ESCALATE};
    }
    cp_depth: coverpoint outst {
      bins one = {1}; bins low = {[2:7]}; bins high = {[8:15]}; bins full = {16};
    }
    cx_replay_depth: cross cp_kind, cp_depth {
      ignore_bins not_replay = binsof(cp_kind) intersect
        {ucie_link_evt::EV_CRC_ERR, ucie_link_evt::EV_SEQ_AHEAD, ucie_link_evt::EV_SEQ_DUP,
         ucie_link_evt::EV_NAK_SENT, ucie_link_evt::EV_ESCALATE};
    }
  endgroup

  covergroup cg_window with function sample(int unsigned outst);
    cp_outst: coverpoint outst {
      bins empty = {0}; bins b1_3 = {[1:3]}; bins b4_7 = {[4:7]};
      bins b8_11 = {[8:11]}; bins b12_15 = {[12:15]};
    }
  endgroup

  covergroup cg_lanes with function sample(int unsigned nbad, int unsigned pos);
    cp_nbad: coverpoint nbad { bins none = {0}; bins one = {1}; bins two = {2}; bins too_many = {[3:18]}; }
    cp_pos:  coverpoint pos  { bins lane0 = {0}; bins low = {[1:7]}; bins high = {[8:15]};
                               bins spare = {[16:17]}; }
  endgroup

  covergroup cg_pm with function sample(bit [1:0] pm_type, bit responder);
    cp_type: coverpoint pm_type { bins l1 = {1}; bins l2 = {2}; }
    cp_role: coverpoint responder { bins initiator = {0}; bins responder = {1}; }
    cx_pm: cross cp_type, cp_role;
  endgroup

  covergroup cg_sb with function sample(bit [7:0] op);
    cp_op: coverpoint op {
      bins param_req = {8'h01}; bins param_rsp = {8'h02}; bins mask_req = {8'h03};
      bins mask_rsp  = {8'h04}; bins act_req   = {8'h05}; bins act_rsp  = {8'h06};
      bins rtr_req   = {8'h07}; bins rtr_rsp   = {8'h08}; bins pm_req   = {8'h09};
      bins pm_rsp    = {8'h0A};
    }
  endgroup

  covergroup cg_traffic with function sample(int kind, int unsigned gap);
    cp_kind: coverpoint kind { bins random = {0}; bins zeros = {1}; bins ones = {2};
                               bins alt = {3}; bins incr = {4}; }
    cp_gap:  coverpoint gap  { bins back2back = {0}; bins short_gap = {[1:3]};
                               bins long_gap = {[4:$]}; }
  endgroup
`endif

  // ===========================================================================
  function new(string name, uvm_component parent);
    super.new(name, parent);
    link_imp    = new("link_imp", this);
    traffic_imp = new("traffic_imp", this);
`ifndef VERILATOR
    cg_state   = new();
    cg_retry   = new();
    cg_window  = new();
    cg_lanes   = new();
    cg_pm      = new();
    cg_sb      = new();
    cg_traffic = new();
`endif
    build_model();
  endfunction

  // mk("group", "bin1,bin2,...") creates a group from a comma-separated list
  function ucie_cov_group mk(string n, string csv);
    ucie_cov_group g = new(n);
    string cur;
    cur = "";
    for (int i = 0; i < csv.len(); i++) begin
      if (csv[i] == ",") begin g.add(cur); cur = ""; end
      else cur = {cur, string'(csv[i])};
    end
    if (cur != "") g.add(cur);
    groups.push_back(g);
    return g;
  endfunction

  // The portable model mirrors the covergroup bins above one-to-one.
  function void build_model();
    g_state = mk("link_state", "RESET,SBINIT,LANE_TRAIN,LINKINIT,ACTIVE,RETRAIN,PM_DRAIN,PM_WAIT,L1,L2,LINKERROR");
    g_trans = mk("link_transition", "RESET->SBINIT,SBINIT->LANE_TRAIN,LANE_TRAIN->LINKINIT,LINKINIT->ACTIVE,ACTIVE->RETRAIN,ACTIVE->LANE_TRAIN,RETRAIN->LANE_TRAIN,ACTIVE->PM_DRAIN,PM_DRAIN->PM_WAIT,PM_DRAIN->L1,PM_WAIT->L1,PM_DRAIN->L2,PM_WAIT->L2,L1->RETRAIN,L1->LANE_TRAIN,L2->SBINIT,SBINIT->LINKERROR,LANE_TRAIN->LINKERROR,LINKERROR->RESET,ACTIVE->RESET,L2->RESET");
    g_retry = mk("retry_event", "EV_CRC_ERR,EV_SEQ_AHEAD,EV_SEQ_DUP,EV_NAK_SENT,EV_REPLAY_NAK,EV_REPLAY_TMO,EV_REPLAY_RTR,EV_ESCALATE");
    g_replay_depth = mk("replay_x_depth", "EV_REPLAY_NAK@one,EV_REPLAY_NAK@low,EV_REPLAY_NAK@high,EV_REPLAY_NAK@full,EV_REPLAY_TMO@one,EV_REPLAY_TMO@low,EV_REPLAY_TMO@high,EV_REPLAY_TMO@full,EV_REPLAY_RTR@one,EV_REPLAY_RTR@low,EV_REPLAY_RTR@high,EV_REPLAY_RTR@full");
    g_window    = mk("tx_window_level", "empty,1-3,4-7,8-11,12-15");
    g_lanes_n   = mk("lane_repair_count", "none,one,two,too_many");
    g_lanes_pos = mk("lane_repair_position", "lane0,low_1-7,high_8-15,spare_16-17");
    g_sb        = mk("sideband_opcode", "PARAM_REQ,PARAM_RSP,MASK_REQ,MASK_RSP,ACTIVE_REQ,ACTIVE_RSP,RETRAIN_REQ,RETRAIN_RSP,PM_REQ,PM_RSP,PARITY_ERROR");
    g_pm        = mk("power_mgmt", "L1/initiator,L1/responder,L2/initiator,L2/responder");
    g_rtr_cause = mk("retrain_cause", "escalation,protocol_request,remote_request,l1_exit");
    g_err       = mk("link_error_cause", "timeout,param_mismatch,too_many_bad_lanes");
    g_traffic   = mk("traffic", "kind:random,kind:zeros,kind:ones,kind:alt,kind:incr,gap:back2back,gap:1-3,gap:4+");
  endfunction

  static function string depth_bucket(int unsigned o);
    if (o == 1)       return "one";
    else if (o <= 7)  return "low";
    else if (o <= 15) return "high";
    else              return "full";
  endfunction

  // ---------------------------------------------------------------- sampling
  function void write_link(ucie_link_evt e);
    string fs, ts;
    case (e.kind)
      ucie_link_evt::EV_STATE: begin
        fs = ucie_link_monitor::state_name(e.from_state);
        ts = ucie_link_monitor::state_name(e.to_state);
        g_state.hit(ts);
        g_trans.hit({fs, "->", ts});
`ifndef VERILATOR
        cg_state.sample(e.from_state, e.to_state);
`endif
        // what triggered a retrain?
        if (e.from_state == 4 && e.to_state == 5)
          g_rtr_cause.hit(escalated[e.die] ? "escalation" : "protocol_request");
        if ((e.from_state inside {4, 6, 7}) && e.to_state == 2) g_rtr_cause.hit("remote_request");
        if (e.from_state == 8 && (e.to_state inside {2, 5}))    g_rtr_cause.hit("l1_exit");
        if (e.to_state != 4) escalated[e.die] = 0;
        if (e.to_state == 10) note_link_error(e.err_cause);
      end
      ucie_link_evt::EV_PM_ENTRY: begin
        g_pm.hit($sformatf("%s/%s", e.to_state == 8 ? "L1" : "L2",
                                     e.pm_responder ? "responder" : "initiator"));
`ifndef VERILATOR
        cg_pm.sample(e.to_state == 8 ? 2'd1 : 2'd2, e.pm_responder);
`endif
      end
      ucie_link_evt::EV_SEND_NEW: begin
        if (e.outstanding == 0)       g_window.hit("empty");
        else if (e.outstanding <= 3)  g_window.hit("1-3");
        else if (e.outstanding <= 7)  g_window.hit("4-7");
        else if (e.outstanding <= 11) g_window.hit("8-11");
        else                          g_window.hit("12-15");
`ifndef VERILATOR
        cg_window.sample(e.outstanding);
`endif
      end
      ucie_link_evt::EV_SB_RX: begin
        case (e.sb_op)
          8'h01: g_sb.hit("PARAM_REQ");   8'h02: g_sb.hit("PARAM_RSP");
          8'h03: g_sb.hit("MASK_REQ");    8'h04: g_sb.hit("MASK_RSP");
          8'h05: g_sb.hit("ACTIVE_REQ");  8'h06: g_sb.hit("ACTIVE_RSP");
          8'h07: g_sb.hit("RETRAIN_REQ"); 8'h08: g_sb.hit("RETRAIN_RSP");
          8'h09: g_sb.hit("PM_REQ");      8'h0A: g_sb.hit("PM_RSP");
          default: ;
        endcase
`ifndef VERILATOR
        cg_sb.sample(e.sb_op);
`endif
      end
      ucie_link_evt::EV_SB_PERR: g_sb.hit("PARITY_ERROR");
      ucie_link_evt::EV_TRAIN_DONE: begin
        int unsigned nb;
        nb = $countones(e.mask);
        g_lanes_n.hit(nb == 0 ? "none" : nb == 1 ? "one" : nb == 2 ? "two" : "too_many");
        for (int p = 0; p < 18; p++) if (e.mask[p]) begin
          g_lanes_pos.hit(p == 0 ? "lane0" : p <= 7 ? "low_1-7" : p <= 15 ? "high_8-15" : "spare_16-17");
`ifndef VERILATOR
          cg_lanes.sample(nb, p);
`endif
        end
`ifndef VERILATOR
        if (nb == 0) cg_lanes.sample(0, 0);
`endif
      end
      default: begin
        // retry events
        g_retry.hit(e.kind.name());
        if (e.kind inside {ucie_link_evt::EV_REPLAY_NAK, ucie_link_evt::EV_REPLAY_TMO,
                           ucie_link_evt::EV_REPLAY_RTR})
          g_replay_depth.hit({e.kind.name(), "@", depth_bucket(e.outstanding)});
        if (e.kind == ucie_link_evt::EV_ESCALATE) escalated[e.die] = 1;
`ifndef VERILATOR
        cg_retry.sample(int'(e.kind), e.outstanding);
`endif
      end
    endcase
  endfunction

  function void note_link_error(int unsigned cause);
    case (cause)
      1: g_err.hit("timeout");
      2: g_err.hit("param_mismatch");
      3: g_err.hit("too_many_bad_lanes");
      default: ;
    endcase
  endfunction

  function void write_traffic(ucie_flit_item t);
    int k;
    if (t.payload == '0)                 k = 1;
    else if (t.payload == '1)            k = 2;
    else if (t.payload == {64{8'hA5}})   k = 3;
    else if (t.payload[15:0] == 16'h0100 && t.payload[511:496] == 16'h3F3E) k = 4;
    else                                 k = 0;
    case (k)
      1: g_traffic.hit("kind:zeros");
      2: g_traffic.hit("kind:ones");
      3: g_traffic.hit("kind:alt");
      4: g_traffic.hit("kind:incr");
      default: g_traffic.hit("kind:random");
    endcase
    if (t.gap == 0)      g_traffic.hit("gap:back2back");
    else if (t.gap <= 3) g_traffic.hit("gap:1-3");
    else                 g_traffic.hit("gap:4+");
`ifndef VERILATOR
    cg_traffic.sample(k, t.gap);
`endif
  endfunction

  // ---------------------------------------------------------------- report
  function int total_bins();
    int n;
    n = 0;
    for (int i = 0; i < groups.size(); i++) n = n + groups[i].bin_names.size();
    return n;
  endfunction

  function int total_covered();
    int n;
    n = 0;
    for (int i = 0; i < groups.size(); i++) n = n + int'(groups[i].n_covered());
    return n;
  endfunction

  function void report_phase(uvm_phase phase);
    string test_name, fname, line;
    int fd;
    int tot_bins, cov_bins;
    tot_bins = total_bins();
    cov_bins = total_covered();
    if (!$value$plusargs("UVM_TESTNAME=%s", test_name)) test_name = "unknown";
    fname = $sformatf("cov/%s.cov", test_name);
    void'($value$plusargs("COVFILE=%s", fname));
    fd = $fopen(fname, "w");
    line = "\n---------------- functional coverage (this test) ----------------\n";
    foreach (groups[i]) begin
      line = {line, $sformatf("  %-24s %6.1f%%  (%0d/%0d)\n", groups[i].name,
                              groups[i].pct(), groups[i].n_covered(), groups[i].bin_names.size())};
      foreach (groups[i].bin_names[j])
        if (fd) $fdisplay(fd, "%s|%s|%0d", groups[i].name, groups[i].bin_names[j],
                          groups[i].hits[groups[i].bin_names[j]]);
    end
    line = {line, $sformatf("  %-24s %6.1f%%  (%0d/%0d bins)\n", "TOTAL",
                            100.0 * cov_bins / tot_bins, cov_bins, tot_bins)};
    if (fd) $fclose(fd);
    `uvm_info("COV", line, UVM_NONE)
  endfunction
endclass
