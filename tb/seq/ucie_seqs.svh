// =============================================================================
// ucie_seqs.svh  --  stimulus sequences
// -----------------------------------------------------------------------------
// BEGINNER NOTE: a sequence is a small program that generates transactions.
// start_item()/finish_item() is the hand-shake with the driver: the driver
// takes the item, drives it on the pins, and then the next one is made.
// =============================================================================

// Random traffic: n flits, random payload kind, idle gap in [min_gap:max_gap]
class ucie_traffic_seq extends uvm_sequence #(ucie_flit_item);
  `uvm_object_utils(ucie_traffic_seq)

  int unsigned n       = 100;
  int unsigned min_gap = 0;
  int unsigned max_gap = 3;

  function new(string name = "ucie_traffic_seq");
    super.new(name);
  endfunction

  task body();
    repeat (n) begin
      req = ucie_flit_item::type_id::create("req");
      start_item(req);
      req.min_gap = min_gap;
      req.max_gap = max_gap;
      if (!req.randomize()) `uvm_error("SEQ", "randomize failed")
      finish_item(req);
    end
  endtask
endclass
