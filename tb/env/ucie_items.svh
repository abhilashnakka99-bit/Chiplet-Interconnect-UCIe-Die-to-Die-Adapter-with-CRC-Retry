// =============================================================================
// ucie_items.svh  --  transaction (sequence item) classes
// -----------------------------------------------------------------------------
// BEGINNER NOTE:
//   UVM moves data around as objects called "transactions". Instead of
//   wiggling pins, a sequence creates a ucie_flit_item ("send this 64-byte
//   payload"), and the driver turns it into pin activity.
// =============================================================================

// -----------------------------------------------------------------------------
// One 64-byte protocol-layer flit payload
// -----------------------------------------------------------------------------
class ucie_flit_item extends uvm_sequence_item;
  `uvm_object_utils(ucie_flit_item)

  typedef enum int {PK_RANDOM, PK_ZEROS, PK_ONES, PK_ALT, PK_INCR} kind_e;

  rand kind_e          kind;      // payload pattern family
  rand bit [511:0]     payload;   // the 64 bytes
  rand int unsigned    gap;       // idle cycles before this flit

  // knobs set by the sequence before randomize()
  int unsigned         min_gap = 0;
  int unsigned         max_gap = 3;

  // filled in by monitors
  int unsigned         die;       // 0 = A, 1 = B
  time                 t_stamp;

  constraint c_kind { kind dist {PK_RANDOM := 12, PK_ZEROS := 1, PK_ONES := 1,
                                 PK_ALT := 1, PK_INCR := 1}; }
  constraint c_gap  { gap inside {[min_gap : max_gap]}; }

  function new(string name = "ucie_flit_item");
    super.new(name);
  endfunction

  // Corner-case payloads are generated after randomization.
  function void post_randomize();
    case (kind)
      PK_ZEROS: payload = '0;
      PK_ONES:  payload = '1;
      PK_ALT:   payload = {64{8'hA5}};
      PK_INCR:  for (int i = 0; i < 64; i++) payload[i*8 +: 8] = 8'(i);
      default:  ;
    endcase
  endfunction

  function string convert2string();
    return $sformatf("die=%0d kind=%s gap=%0d payload[63:0]=%016h",
                     die, kind.name(), gap, payload[63:0]);
  endfunction

  function void do_copy(uvm_object rhs);
    ucie_flit_item r;
    super.do_copy(rhs);
    if (!$cast(r, rhs)) `uvm_fatal("COPY", "type mismatch")
    kind = r.kind; payload = r.payload; gap = r.gap; die = r.die; t_stamp = r.t_stamp;
  endfunction
endclass

// -----------------------------------------------------------------------------
// Internal link event (from the link monitor, used for coverage)
// -----------------------------------------------------------------------------
class ucie_link_evt extends uvm_sequence_item;
  `uvm_object_utils(ucie_link_evt)

  typedef enum int {
    EV_STATE,        // state change: from_state -> to_state
    EV_CRC_ERR,      // RX dropped a flit with bad CRC
    EV_SEQ_AHEAD,    // RX saw a gap in sequence numbers (lost flit)
    EV_SEQ_DUP,      // RX dropped a duplicate (replayed) flit
    EV_NAK_SENT,     // RX scheduled a NAK
    EV_REPLAY_NAK,   // TX started replay because of NAK
    EV_REPLAY_TMO,   // TX started replay because of timeout
    EV_REPLAY_RTR,   // TX replay after retrain
    EV_ESCALATE,     // TX gave up and requested retrain
    EV_SEND_NEW,     // TX sent a new DATA flit
    EV_SB_RX,        // sideband message received (opcode)
    EV_SB_PERR,      // sideband parity error
    EV_SB_DROP,      // sideband TX FIFO overflow
    EV_TRAIN_DONE,   // lane training result (mask)
    EV_PM_ENTRY      // entered L1/L2 (pm_type, role)
  } kind_e;

  kind_e            kind;
  int unsigned      die;
  logic [3:0]       from_state, to_state;
  int unsigned      outstanding;
  logic [7:0]       sb_op;
  logic [17:0]      mask;
  logic [1:0]       pm_type;
  bit               pm_responder;
  logic [1:0]       err_cause;     // valid on EV_STATE into LINKERROR

  function new(string name = "ucie_link_evt");
    super.new(name);
  endfunction

  function string convert2string();
    return $sformatf("die=%0d %s from=%0d to=%0d outst=%0d op=%02h mask=%05h",
                     die, kind.name(), from_state, to_state, outstanding, sb_op, mask);
  endfunction
endclass
