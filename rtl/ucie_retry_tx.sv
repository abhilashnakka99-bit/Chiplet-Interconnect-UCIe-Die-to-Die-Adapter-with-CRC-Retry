// =============================================================================
// ucie_retry_tx.sv
// -----------------------------------------------------------------------------
// Transmit half of the Flit-mode Retry mechanism (Go-Back-N).
//
// What it does every cycle that the link is up (tx_en_i = 1) -- it ALWAYS
// sends exactly one flit:
//   1. a REPLAYED DATA flit  (if a replay is in progress), else
//   2. a NEW DATA flit       (if the protocol layer has one and the replay
//                             buffer has room), else
//   3. a NOP flit            (keeps ACK/NAK information flowing).
//
// Every flit carries, in its header, the latest ACK/NAK that our own
// receiver wants to tell the partner ("piggy-backing").
//
// Retry bookkeeping (all 6-bit, modulo-64 arithmetic):
//   tx_seq   : sequence number the next NEW flit will get
//   ack_ptr  : oldest sequence number not yet acknowledged
//   outstanding = tx_seq - ack_ptr  (flits sitting in the replay buffer)
//
// Events that start a replay (resend everything from some seq onward):
//   * NAK(E) from the partner      -> replay from E
//   * replay timer expires         -> replay from ack_ptr (lost flit/ACK)
//   * replay_start_i (after retrain)-> replay from ack_ptr
//
// If MAX_REPLAY replays in a row make no forward progress (ack_ptr does not
// move), the link is probably broken (e.g. a dead lane): escalate_o pulses
// and the link state machine starts a retrain.
//
// Pacing: at most one DATA flit every 2 cycles (NOP in between) so the
// receiver's 2-beat unpacker can never overflow.
//
// Output pipeline (for timing): select -> register -> CRC -> flit register,
// i.e. a flit leaves 2 cycles after it is selected.
// =============================================================================
module ucie_retry_tx
#(
  parameter int DEPTH      = 16,    // replay buffer entries (must be <= 31)
  parameter int TIMEOUT    = 256,   // cycles without progress before replay
  parameter int MAX_REPLAY = 4      // replays w/o progress before escalation
)(
  input  logic                 clk,
  input  logic                 rst_n,
  input  logic                 srst,

  input  logic                 tx_en_i,        // link state allows flits
  input  logic                 accept_new_i,   // may send NEW data
  input  logic                 replay_start_i, // pulse: replay all unacked

  // payload from packer
  input  logic                 pay_valid,
  input  logic [ucie_pkg::PAYLOAD_W-1:0] pay_data,
  output logic                 pay_ready,

  // ACK / NAK received from partner (decoded by our retry_rx)
  input  logic                 rem_ack_valid,
  input  logic [ucie_pkg::SEQ_W-1:0]     rem_ack_seq,
  input  logic                 rem_nak_valid,
  input  logic [ucie_pkg::SEQ_W-1:0]     rem_nak_seq,

  // ACK / NAK that our retry_rx wants us to send
  input  logic                 loc_cmd_valid,
  input  logic [1:0]           loc_cmd,
  input  logic [ucie_pkg::SEQ_W-1:0]     loc_cmd_seq,

  // flit out (registered)
  output logic                 flit_valid,
  output logic [ucie_pkg::FLIT_W-1:0]    flit,

  // status / events for the LSM, counters, coverage and SVA
  output logic [ucie_pkg::SEQ_W-1:0]     outstanding_o,
  output logic                 escalate_o,
  output logic                 replay_nak_o,     // pulse: replay due to NAK
  output logic                 replay_tmo_o,     // pulse: replay due to timeout
  output logic                 replay_rtr_o,     // pulse: replay after retrain
  output logic                 sent_new_o,       // pulse: new DATA flit sent
  output logic                 sent_replay_o,    // pulse: replayed DATA sent
  output logic [ucie_pkg::SEQ_W-1:0]     tx_seq_o,
  output logic [ucie_pkg::SEQ_W-1:0]     ack_ptr_o
);

  localparam int AW = $clog2(DEPTH);
  localparam int TW = $clog2(TIMEOUT + 1);

  // ---------------------------------------------------------------- state
  logic [ucie_pkg::SEQ_W-1:0]     tx_seq, ack_ptr, replay_ptr;
  logic                 replaying;
  logic                 last_data;              // pacing
  logic [TW-1:0]        tmr;
  logic [2:0]           nprog;                  // replays without progress

  logic                 pend_valid;             // ACK/NAK waiting to go out
  logic [1:0]           pend_cmd;
  logic [ucie_pkg::SEQ_W-1:0]     pend_seq;

  logic [ucie_pkg::PAYLOAD_W-1:0] rbuf [0:DEPTH-1];           // replay buffer

  logic [ucie_pkg::SEQ_W-1:0] outstanding;
  assign outstanding   = tx_seq - ack_ptr;
  assign outstanding_o = outstanding;
  assign tx_seq_o      = tx_seq;
  assign ack_ptr_o     = ack_ptr;

  // ------------------------------------------------- ACK / NAK processing
  // ACK(s) is valid if s is one of the outstanding seqs.
  // NAK(E) is valid if ack_ptr <= E <= tx_seq (E==tx_seq: nothing to resend).
  logic [ucie_pkg::SEQ_W-1:0] ack_off, nak_off;
  assign ack_off = rem_ack_seq - ack_ptr;
  assign nak_off = rem_nak_seq - ack_ptr;

  logic             nak_ok, ack_ok;
  assign nak_ok = tx_en_i && rem_nak_valid && (nak_off <= outstanding);
  assign ack_ok = tx_en_i && rem_ack_valid && (ack_off <  outstanding);

  logic [ucie_pkg::SEQ_W-1:0] ack_ptr_n;
  always_comb begin
    ack_ptr_n = ack_ptr;
    if (nak_ok)      ack_ptr_n = rem_nak_seq;        // NAK(E) also ACKs E-1
    else if (ack_ok) ack_ptr_n = rem_ack_seq + 1'b1;
  end

  logic progress, progress_q;
  // Same as (ack_ptr_n != ack_ptr), written from the window checks so it is
  // shallower: a valid ACK always moves the pointer (ack_off < outstanding),
  // a valid NAK moves it unless it names ack_ptr itself.
  assign progress = nak_ok ? (nak_off != '0) : ack_ok;
  // TIMING: the watchdogs (replay timer, no-progress counter) look at a
  // registered copy of 'progress'. Seeing progress one cycle late only
  // delays a timeout by one cycle, which is harmless.

  // --------------------------------------------------------- replay start
  logic do_nak_replay, do_tmo_replay, do_rtr_replay;
  assign do_nak_replay = nak_ok && (rem_nak_seq != tx_seq);
  assign do_tmo_replay = tx_en_i && !do_nak_replay && (outstanding != 0) &&
                         !replaying && (tmr == TW'(TIMEOUT));
  assign do_rtr_replay = tx_en_i && replay_start_i && !do_nak_replay &&
                         !do_tmo_replay && (outstanding != 0);

  logic             start_replay;
  logic [ucie_pkg::SEQ_W-1:0] start_ptr;
  assign start_replay = do_nak_replay || do_tmo_replay || do_rtr_replay;
  assign start_ptr    = do_nak_replay ? rem_nak_seq : ack_ptr;

  // ------------------------------------------------------- flit selection
  logic window_full;
  assign window_full = (outstanding >= ucie_pkg::SEQ_W'(DEPTH));

  logic send_replay, send_new;
  assign send_replay = tx_en_i && replaying && !last_data;
  assign send_new    = tx_en_i && !replaying && !last_data && accept_new_i &&
                       pay_valid && !window_full;

  assign pay_ready = send_new;

  logic [1:0]           cur_type;
  logic [ucie_pkg::SEQ_W-1:0]     cur_seq;
  logic [ucie_pkg::PAYLOAD_W-1:0] cur_pay;
  always_comb begin
    cur_type = ucie_pkg::FT_NOP;
    cur_seq  = '0;
    cur_pay  = '0;
    if (send_replay) begin
      cur_type = ucie_pkg::FT_DATA;
      cur_seq  = replay_ptr;
      cur_pay  = rbuf[replay_ptr[AW-1:0]];
    end else if (send_new) begin
      cur_type = ucie_pkg::FT_DATA;
      cur_seq  = tx_seq;
      cur_pay  = pay_data;
    end
  end

  logic [ucie_pkg::HDR_W-1:0] cur_hdr;
  assign cur_hdr = {cur_type,
                    pend_valid ? pend_cmd : ucie_pkg::AC_NONE,
                    cur_seq,
                    pend_valid ? pend_seq : {ucie_pkg::SEQ_W{1'b0}}};

  // TIMING: two-stage output pipeline.
  //   stage 1 (s1_*): the selected header + payload are registered
  //   stage 2       : CRC of the registered flit, then the flit register
  // so the ACK/NAK -> replay-select -> payload-mux logic and the 528-bit CRC
  // tree are in different clock cycles.
  logic                           s1_valid;
  logic [ucie_pkg::HDR_W-1:0]     s1_hdr;
  logic [ucie_pkg::PAYLOAD_W-1:0] s1_pay;
  logic [ucie_pkg::CRC_W-1:0]     s1_crc;
  ucie_crc16 u_crc (.data_i({s1_pay, s1_hdr}), .crc_o(s1_crc));

  // A pending NAK must not be overwritten by a "re-ACK" of older data,
  // otherwise the partner would never learn it has to replay.
  logic take_cmd;
  assign take_cmd = loc_cmd_valid &&
                    !(pend_valid && pend_cmd == ucie_pkg::AC_NAK && loc_cmd == ucie_pkg::AC_ACK &&
                      loc_cmd_seq != pend_seq);

  // ------------------------------------------------------------ registers
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      tx_seq     <= '0;
      ack_ptr    <= '0;
      replay_ptr <= '0;
      replaying  <= 1'b0;
      last_data  <= 1'b0;
      tmr        <= '0;
      nprog      <= '0;
      progress_q <= 1'b0;
      pend_valid <= 1'b0;
      pend_cmd   <= ucie_pkg::AC_NONE;
      pend_seq   <= '0;
      s1_valid   <= 1'b0;
      s1_hdr     <= '0;
      s1_pay     <= '0;
      flit_valid <= 1'b0;
      flit       <= '0;
      escalate_o <= 1'b0;
    end else if (srst) begin
      tx_seq     <= '0;
      ack_ptr    <= '0;
      replay_ptr <= '0;
      replaying  <= 1'b0;
      last_data  <= 1'b0;
      tmr        <= '0;
      nprog      <= '0;
      progress_q <= 1'b0;
      pend_valid <= 1'b0;
      s1_valid   <= 1'b0;
      flit_valid <= 1'b0;
      escalate_o <= 1'b0;
    end else begin
      escalate_o <= 1'b0;

      // ---- output pipeline (stage 1: select, stage 2: CRC + flit)
      s1_valid   <= tx_en_i;
      if (tx_en_i) begin
        s1_hdr <= cur_hdr;
        s1_pay <= cur_pay;
      end
      flit_valid <= s1_valid && tx_en_i;     // drop the in-flight flit if the link stops
      if (s1_valid) flit <= {s1_crc, s1_pay, s1_hdr};
      last_data  <= tx_en_i && (send_replay || send_new);

      // ---- pending ACK/NAK slot
      if (take_cmd) begin
        pend_valid <= 1'b1;
        pend_cmd   <= loc_cmd;
        pend_seq   <= loc_cmd_seq;
      end else if (tx_en_i) begin
        pend_valid <= 1'b0;          // it was just transmitted
      end

      // ---- new data
      if (send_new) begin
        rbuf[tx_seq[AW-1:0]] <= pay_data;
        tx_seq               <= tx_seq + 1'b1;
      end

      // ---- acknowledgements
      ack_ptr <= ack_ptr_n;

      // ---- replay engine
      if (start_replay) begin
        replaying  <= 1'b1;
        replay_ptr <= start_ptr;
      end else if (send_replay) begin
        replay_ptr <= replay_ptr + 1'b1;
        if (replay_ptr + 1'b1 == tx_seq) replaying <= 1'b0;
      end else if (replaying && replay_ptr == tx_seq) begin
        replaying <= 1'b0;           // nothing left (everything got ACKed)
      end

      // ---- replay timer: runs while something is outstanding
      progress_q <= progress;
      if (!tx_en_i || progress_q || start_replay || outstanding == 0 || replaying)
        tmr <= '0;
      else if (tmr != TW'(TIMEOUT))
        tmr <= tmr + 1'b1;

      // ---- progress watchdog -> escalation to retrain
      if (do_nak_replay || do_tmo_replay) begin
        if (progress_q) begin
          nprog <= 3'd1;
        end else if (nprog == 3'(MAX_REPLAY - 1)) begin
          nprog      <= '0;
          escalate_o <= 1'b1;
        end else begin
          nprog <= nprog + 1'b1;
        end
      end else if (progress_q) begin
        nprog <= '0;
      end
    end
  end

  // ---------------------------------------------------------- event outputs
  assign replay_nak_o  = do_nak_replay;
  assign replay_tmo_o  = do_tmo_replay;
  assign replay_rtr_o  = do_rtr_replay;
  assign sent_new_o    = send_new;
  assign sent_replay_o = send_replay;

endmodule
