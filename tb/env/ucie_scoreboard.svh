// =============================================================================
// ucie_scoreboard.svh  --  end-to-end data checker
// -----------------------------------------------------------------------------
// The adapter's job is simple to state: every 64-byte payload accepted from
// the protocol layer on one die must come out of the other die EXACTLY ONCE,
// IN ORDER, UNCHANGED -- no matter how many CRC errors, dropped flits,
// replays, retrains or lane repairs happen in between.
//
// So the scoreboard keeps two FIFOs of expected payloads:
//     q_ab : accepted at A, not yet delivered at B
//     q_ba : accepted at B, not yet delivered at A
// Each delivered payload must match the head of the right FIFO.
// At the end of the test both FIFOs must be empty (nothing lost).
// =============================================================================

`uvm_analysis_imp_decl(_a_tx)
`uvm_analysis_imp_decl(_a_rx)
`uvm_analysis_imp_decl(_b_tx)
`uvm_analysis_imp_decl(_b_rx)

class ucie_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(ucie_scoreboard)

  uvm_analysis_imp_a_tx #(ucie_flit_item, ucie_scoreboard) a_tx_imp;
  uvm_analysis_imp_a_rx #(ucie_flit_item, ucie_scoreboard) a_rx_imp;
  uvm_analysis_imp_b_tx #(ucie_flit_item, ucie_scoreboard) b_tx_imp;
  uvm_analysis_imp_b_rx #(ucie_flit_item, ucie_scoreboard) b_rx_imp;

  bit [511:0]  q_ab[$], q_ba[$];
  int unsigned n_sent_ab, n_sent_ba, n_ok_ab, n_ok_ba, n_bad;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    a_tx_imp = new("a_tx_imp", this);
    a_rx_imp = new("a_rx_imp", this);
    b_tx_imp = new("b_tx_imp", this);
    b_rx_imp = new("b_rx_imp", this);
  endfunction

  function void write_a_tx(ucie_flit_item t);
    q_ab.push_back(t.payload);
    n_sent_ab++;
  endfunction

  function void write_b_tx(ucie_flit_item t);
    q_ba.push_back(t.payload);
    n_sent_ba++;
  endfunction

  function void write_b_rx(ucie_flit_item t);   // arrived at B, came from A
    check("A->B", q_ab, t.payload, n_ok_ab);
  endfunction

  function void write_a_rx(ucie_flit_item t);   // arrived at A, came from B
    check("B->A", q_ba, t.payload, n_ok_ba);
  endfunction

  function void check(string dir, ref bit [511:0] q[$], input bit [511:0] got,
                      ref int unsigned n_ok);
    bit [511:0] exp;
    if (q.size() == 0) begin
      n_bad++;
      `uvm_error("SB_EXTRA", $sformatf("%s: unexpected payload delivered (duplicate?) %0h",
                                       dir, got[63:0]))
      return;
    end
    exp = q.pop_front();
    if (exp !== got) begin
      n_bad++;
      `uvm_error("SB_MISMATCH", $sformatf("%s: payload #%0d mismatch\n  exp=%0h\n  got=%0h",
                                          dir, n_ok, exp, got))
    end else begin
      n_ok++;
    end
  endfunction

  function int unsigned pending();
    return q_ab.size() + q_ba.size();
  endfunction

  function void check_phase(uvm_phase phase);
    if (q_ab.size() != 0)
      `uvm_error("SB_LOST", $sformatf("A->B: %0d payload(s) never delivered", q_ab.size()))
    if (q_ba.size() != 0)
      `uvm_error("SB_LOST", $sformatf("B->A: %0d payload(s) never delivered", q_ba.size()))
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf("A->B: sent %0d, delivered OK %0d | B->A: sent %0d, delivered OK %0d | errors %0d",
                              n_sent_ab, n_ok_ab, n_sent_ba, n_ok_ba, n_bad), UVM_NONE)
  endfunction
endclass
