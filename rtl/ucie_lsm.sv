// =============================================================================
// ucie_lsm.sv  --  Link State Machine
// -----------------------------------------------------------------------------
// Brings the die-to-die link up, keeps it up, and takes it into low power.
//
//   RESET --lp_state_req--> SBINIT --params OK--> LANE_TRAIN --masks swapped-->
//   LINKINIT --both ready--> ACTIVE
//
//   ACTIVE --escalation / lp_retrain_req--> RETRAIN --ack--> LANE_TRAIN
//   ACTIVE --partner RETRAIN_REQ------------------------->  LANE_TRAIN
//   ACTIVE --lp_pm_req / partner PM_REQ--> PM_DRAIN --> (PM_WAIT) --> L1 / L2
//   L1 --lp_wake_req--> RETRAIN ...      L2 --partner PARAM_REQ--> SBINIT
//   any handshake timeout / bad params / >2 bad lanes  --> LINKERROR
//   lp_state_req = 0 (from any state)                   --> RESET
//
// Every handshake is a symmetric REQ/RSP over the sideband:
//   * we keep re-sending our REQ every RESEND cycles while in the state,
//   * we answer every REQ from the partner with a RSP (in any sane state),
//   * we leave the state once we have BOTH received the partner's REQ and
//     the partner's RSP to our REQ.
// Re-sending makes the protocol survive lost / corrupted sideband messages.
//
// BEGINNER NOTE: the coding style is the classic "two-process FSM":
//   always_comb  -> computes state_n (next state) from state_q and inputs
//   always_ff    -> registers state_n into state_q on the clock edge
// =============================================================================
module ucie_lsm
#(
  parameter int RESEND     = 512,     // sideband REQ re-send period (cycles)
  parameter int HS_TIMEOUT = 20000    // handshake timeout (cycles)
)(
  input  logic                clk,
  input  logic                rst_n,

  // protocol-layer control
  input  logic                lp_state_req,   // 1 = bring/keep link up
  input  logic [1:0]          lp_pm_req,      // PM_NONE / PM_L1 / PM_L2
  input  logic                lp_wake_req,    // leave L1
  input  logic                lp_retrain_req, // force a retrain
  input  logic [7:0]          cfg_caps,       // our capabilities

  // sideband
  input  logic                sb_rx_valid,
  input  logic [ucie_pkg::SB_MSG_W-1:0] sb_rx_msg,
  output logic                sb_push_a,      // responses
  output logic [ucie_pkg::SB_MSG_W-1:0] sb_msg_a,
  output logic                sb_push_b,      // requests
  output logic [ucie_pkg::SB_MSG_W-1:0] sb_msg_b,

  // retry / datapath status
  input  logic                escalate_i,
  input  logic                outstanding_zero_i,
  input  logic                packer_empty_i,

  // lane trainer
  input  logic                train_done_i,
  input  logic [ucie_pkg::N_PHY-1:0]    train_mask_i,
  output logic                train_start_o,
  output logic                train_mode_o,

  // datapath control
  output logic [3:0]          state_o,
  output logic                retry_srst_o,
  output logic                tx_en_o,
  output logic                rx_en_o,
  output logic                packer_accept_o,
  output logic                retry_accept_o,
  output logic                replay_start_o,
  output logic [ucie_pkg::N_PHY-1:0]    tx_mask_o,      // partner-measured (our TX wires)
  output logic [ucie_pkg::N_PHY-1:0]    rx_mask_o,      // we measured (our RX wires)

  // status
  output logic [15:0]         retrain_cnt_o,
  output logic [1:0]          err_cause_o     // 0 none,1 timeout,2 params,3 lanes
);

  localparam int RW = $clog2(RESEND);
  localparam int TW = $clog2(HS_TIMEOUT + 1);

  logic [3:0] state_q, state_n, prev_q;
  logic       entered;                       // first cycle in a new state
  assign entered = (state_q != prev_q);

  // Handshake flags are cleared on the clock edge that ENTERS a state, so
  // the new state never sees stale flags from its previous visit.
  logic to_sbinit, to_train, to_retrain, to_pmwait;
  assign to_sbinit  = (state_n == ucie_pkg::LS_SBINIT)     && (state_q != ucie_pkg::LS_SBINIT);
  assign to_train   = (state_n == ucie_pkg::LS_LANE_TRAIN) && (state_q != ucie_pkg::LS_LANE_TRAIN);
  assign to_retrain = (state_n == ucie_pkg::LS_RETRAIN)    && (state_q != ucie_pkg::LS_RETRAIN);
  assign to_pmwait  = (state_n == ucie_pkg::LS_PM_WAIT)    && (state_q != ucie_pkg::LS_PM_WAIT);
  assign state_o = state_q;

  // --------------------------------------------------------- sideband decode
  logic [7:0]  op;
  logic [47:0] sbd;
  // TIMING: received sideband messages are registered once more before they
  // are decoded, so decode and next-state logic start from a flop.
  logic                          sbv_q;
  logic [ucie_pkg::SB_MSG_W-1:0] sbm_q;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      sbv_q <= 1'b0;
      sbm_q <= '0;
    end else begin
      sbv_q <= sb_rx_valid;
      sbm_q <= sb_rx_msg;
    end
  end
  assign op  = sbm_q[7:0];
  assign sbd = sbm_q[55:8];

  logic ev_param_req, ev_param_rsp, ev_mask_req, ev_mask_rsp;
  logic ev_act_req, ev_act_rsp, ev_rtr_req, ev_rtr_rsp, ev_pm_req, ev_pm_rsp;
  assign ev_param_req = sbv_q && op == ucie_pkg::SB_PARAM_REQ;
  assign ev_param_rsp = sbv_q && op == ucie_pkg::SB_PARAM_RSP;
  assign ev_mask_req  = sbv_q && op == ucie_pkg::SB_MASK_REQ;
  assign ev_mask_rsp  = sbv_q && op == ucie_pkg::SB_MASK_RSP;
  assign ev_act_req   = sbv_q && op == ucie_pkg::SB_ACTIVE_REQ;
  assign ev_act_rsp   = sbv_q && op == ucie_pkg::SB_ACTIVE_RSP;
  assign ev_rtr_req   = sbv_q && op == ucie_pkg::SB_RETRAIN_REQ;
  assign ev_rtr_rsp   = sbv_q && op == ucie_pkg::SB_RETRAIN_RSP;
  assign ev_pm_req    = sbv_q && op == ucie_pkg::SB_PM_REQ;
  assign ev_pm_rsp    = sbv_q && op == ucie_pkg::SB_PM_RSP;

  logic alive;   // states in which we talk on the sideband at all
  assign alive = (state_q != ucie_pkg::LS_RESET) && (state_q != ucie_pkg::LS_LINKERROR);

  // ------------------------------------------------------- handshake flags
  logic got_param_req, got_param_rsp, got_mask_req, got_mask_rsp;
  logic got_act_req, got_act_rsp, got_rtr_rsp, got_pm_rsp, train_done_q;
  logic [7:0]       remote_caps;
  logic [ucie_pkg::N_PHY-1:0] remote_mask;
  logic             pm_resp_role;    // 1 = partner asked us for PM
  logic [1:0]       pm_type;

  logic [TW-1:0] st_cnt;
  logic          hs_timeout;
  assign hs_timeout = (st_cnt == TW'(HS_TIMEOUT)) && !entered;

  // "Too many bad lanes" is computed once, when a mask arrives (TIMING:
  // keeps the 18-bit popcounts out of the next-state logic).
  logic rx_bad_q, remote_bad_q;

  logic caps_ok;
  assign caps_ok = cfg_caps[ucie_pkg::CAP_68B] && remote_caps[ucie_pkg::CAP_68B] &&
                   cfg_caps[ucie_pkg::CAP_RETRY] && remote_caps[ucie_pkg::CAP_RETRY];

  // TIMING: "TX side drained" is registered (the ACK -> outstanding-count
  // path is long). Both conditions are sampled together: in the cycle the
  // packer hands its last flit to retry_tx the packer is not yet empty, so a
  // stale "nothing outstanding" can never be seen as drained. The flag is
  // also ignored on the first cycle of a state.
  logic drained_q, drained;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) drained_q <= 1'b0;
    else        drained_q <= outstanding_zero_i && packer_empty_i;
  end
  assign drained = drained_q && !entered;

  // ------------------------------------------------------------ next state
  always_comb begin
    state_n = state_q;
    case (state_q)
      ucie_pkg::LS_RESET:
        if (lp_state_req) state_n = ucie_pkg::LS_SBINIT;

      ucie_pkg::LS_SBINIT:
        if (got_param_req && got_param_rsp) state_n = caps_ok ? ucie_pkg::LS_LANE_TRAIN : ucie_pkg::LS_LINKERROR;
        else if (hs_timeout)                state_n = ucie_pkg::LS_LINKERROR;

      ucie_pkg::LS_LANE_TRAIN:
        if (train_done_q && rx_bad_q)                                state_n = ucie_pkg::LS_LINKERROR;
        else if (train_done_q && got_mask_req && got_mask_rsp)
          state_n = remote_bad_q ? ucie_pkg::LS_LINKERROR : ucie_pkg::LS_LINKINIT;
        else if (hs_timeout)                                         state_n = ucie_pkg::LS_LINKERROR;

      ucie_pkg::LS_LINKINIT:
        if (ev_rtr_req)                      state_n = ucie_pkg::LS_LANE_TRAIN;
        else if (got_act_req && got_act_rsp) state_n = ucie_pkg::LS_ACTIVE;
        else if (hs_timeout)                 state_n = ucie_pkg::LS_LINKERROR;

      ucie_pkg::LS_ACTIVE:
        if (ev_rtr_req)                          state_n = ucie_pkg::LS_LANE_TRAIN;
        else if (escalate_i || lp_retrain_req)   state_n = ucie_pkg::LS_RETRAIN;
        else if (ev_pm_req || lp_pm_req != ucie_pkg::PM_NONE) state_n = ucie_pkg::LS_PM_DRAIN;

      ucie_pkg::LS_RETRAIN:
        if (got_rtr_rsp || ev_rtr_req) state_n = ucie_pkg::LS_LANE_TRAIN;
        else if (hs_timeout)           state_n = ucie_pkg::LS_LINKERROR;

      ucie_pkg::LS_PM_DRAIN:
        if (ev_rtr_req)                      state_n = ucie_pkg::LS_LANE_TRAIN;
        else if (escalate_i)                 state_n = ucie_pkg::LS_RETRAIN;
        else if (drained && (pm_resp_role || ev_pm_req))
                                             state_n = (pm_type == ucie_pkg::PM_L2) ? ucie_pkg::LS_L2 : ucie_pkg::LS_L1;
        else if (drained)                    state_n = ucie_pkg::LS_PM_WAIT;
        else if (hs_timeout)                 state_n = ucie_pkg::LS_ACTIVE;   // abort PM

      ucie_pkg::LS_PM_WAIT:
        if (ev_rtr_req)                      state_n = ucie_pkg::LS_LANE_TRAIN;
        else if (escalate_i)                 state_n = ucie_pkg::LS_RETRAIN;
        else if (got_pm_rsp)                 state_n = (pm_type == ucie_pkg::PM_L2) ? ucie_pkg::LS_L2 : ucie_pkg::LS_L1;
        else if (hs_timeout)                 state_n = ucie_pkg::LS_ACTIVE;   // abort PM

      ucie_pkg::LS_L1:
        if (ev_rtr_req)       state_n = ucie_pkg::LS_LANE_TRAIN;
        else if (lp_wake_req) state_n = ucie_pkg::LS_RETRAIN;

      ucie_pkg::LS_L2:
        if (ev_param_req) state_n = ucie_pkg::LS_SBINIT;   // remote wake -> full re-init

      ucie_pkg::LS_LINKERROR: ;                             // only lp_state_req=0 exits

      default: state_n = ucie_pkg::LS_RESET;
    endcase

    if (!lp_state_req) state_n = ucie_pkg::LS_RESET;       // link disable wins
  end

  // --------------------------------------------------- sideband responses
  // (port A: answer the partner's requests)
  always_comb begin
    sb_push_a = 1'b0;
    sb_msg_a  = '0;
    if (alive) begin
      if (ev_param_req) begin
        sb_push_a = 1'b1; sb_msg_a = ucie_pkg::sb_msg(ucie_pkg::SB_PARAM_RSP, {40'd0, cfg_caps});
      end else if (ev_mask_req) begin
        sb_push_a = 1'b1; sb_msg_a = ucie_pkg::sb_msg(ucie_pkg::SB_MASK_RSP, 48'd0);
      end else if (ev_act_req) begin
        sb_push_a = 1'b1; sb_msg_a = ucie_pkg::sb_msg(ucie_pkg::SB_ACTIVE_RSP, 48'd0);
      end else if (ev_rtr_req && state_q != ucie_pkg::LS_SBINIT && state_q != ucie_pkg::LS_L2) begin
        sb_push_a = 1'b1; sb_msg_a = ucie_pkg::sb_msg(ucie_pkg::SB_RETRAIN_RSP, 48'd0);
      end else if (ev_pm_req && (state_q == ucie_pkg::LS_PM_WAIT || state_q == ucie_pkg::LS_L1 ||
                                 state_q == ucie_pkg::LS_L2)) begin
        sb_push_a = 1'b1; sb_msg_a = ucie_pkg::sb_msg(ucie_pkg::SB_PM_RSP, 48'd0);
      end
    end
    // PM responder: answer once drained, right when we enter L1/L2
    if (state_q == ucie_pkg::LS_PM_DRAIN && (state_n == ucie_pkg::LS_L1 || state_n == ucie_pkg::LS_L2)) begin
      sb_push_a = 1'b1; sb_msg_a = ucie_pkg::sb_msg(ucie_pkg::SB_PM_RSP, 48'd0);
    end
  end

  // ------------------------------------------------ sideband requests (B)
  logic        want_req;
  logic [63:0] req_msg;
  always_comb begin
    want_req = 1'b0;
    req_msg  = '0;
    case (state_q)
      ucie_pkg::LS_SBINIT:     begin want_req = 1'b1;         req_msg = ucie_pkg::sb_msg(ucie_pkg::SB_PARAM_REQ,  {40'd0, cfg_caps}); end
      ucie_pkg::LS_LANE_TRAIN: begin want_req = train_done_q; req_msg = ucie_pkg::sb_msg(ucie_pkg::SB_MASK_REQ,   {30'd0, rx_mask_o}); end
      ucie_pkg::LS_LINKINIT:   begin want_req = 1'b1;         req_msg = ucie_pkg::sb_msg(ucie_pkg::SB_ACTIVE_REQ, 48'd0); end
      ucie_pkg::LS_RETRAIN:    begin want_req = 1'b1;         req_msg = ucie_pkg::sb_msg(ucie_pkg::SB_RETRAIN_REQ,48'd0); end
      ucie_pkg::LS_PM_WAIT:    begin want_req = 1'b1;         req_msg = ucie_pkg::sb_msg(ucie_pkg::SB_PM_REQ,     {46'd0, pm_type}); end
      default: ;
    endcase
  end

  logic [RW-1:0] req_tmr;
  assign sb_push_b = want_req && (req_tmr == 0) && !entered;
  assign sb_msg_b  = req_msg;

  // ------------------------------------------------------------ registers
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state_q       <= ucie_pkg::LS_RESET;
      prev_q        <= ucie_pkg::LS_RESET;
      st_cnt        <= '0;
      req_tmr       <= '0;
      rx_bad_q      <= 1'b0;
      remote_bad_q  <= 1'b0;
      got_param_req <= 1'b0; got_param_rsp <= 1'b0;
      got_mask_req  <= 1'b0; got_mask_rsp  <= 1'b0;
      got_act_req   <= 1'b0; got_act_rsp   <= 1'b0;
      got_rtr_rsp   <= 1'b0; got_pm_rsp    <= 1'b0;
      train_done_q  <= 1'b0;
      remote_caps   <= '0;
      remote_mask   <= '0;
      rx_mask_o     <= '0;
      tx_mask_o     <= '0;
      pm_resp_role  <= 1'b0;
      pm_type       <= ucie_pkg::PM_NONE;
      retrain_cnt_o <= '0;
      err_cause_o   <= 2'd0;
    end else begin
      prev_q  <= state_q;
      state_q <= state_n;

      // time spent in the current state (for handshake time-outs)
      if (entered)                          st_cnt <= '0;
      else if (st_cnt != TW'(HS_TIMEOUT))   st_cnt <= st_cnt + 1'b1;

      // REQ re-send timer
      if (entered)                     req_tmr <= '0;
      else if (sb_push_b)              req_tmr <= RW'(RESEND - 1);
      else if (req_tmr != 0)           req_tmr <= req_tmr - 1'b1;

      // ---------------- flags: cleared when entering a state, set by events.
      // The clears come first and the sets after them, so if a partner
      // message arrives on the very edge we enter a state, the SET wins
      // (last nonblocking assignment wins) and the message is not lost.
      if (to_sbinit) begin
        got_param_req <= 1'b0; got_param_rsp <= 1'b0;
        rx_mask_o     <= '0;   tx_mask_o     <= '0;
        rx_bad_q      <= 1'b0; remote_bad_q  <= 1'b0;
      end
      if (to_train) begin
        got_mask_req <= 1'b0; got_mask_rsp <= 1'b0;
        got_act_req  <= 1'b0; got_act_rsp  <= 1'b0;
        train_done_q <= 1'b0;
      end
      if (to_retrain) got_rtr_rsp <= 1'b0;
      if (to_pmwait)  got_pm_rsp  <= 1'b0;

      if (alive) begin
        if (ev_param_req) begin got_param_req <= 1'b1; remote_caps <= sbd[7:0]; end
        if (ev_param_rsp) begin got_param_rsp <= 1'b1; remote_caps <= sbd[7:0]; end
        if (ev_mask_req) begin
          got_mask_req <= 1'b1;
          remote_mask  <= sbd[ucie_pkg::N_PHY-1:0];
          remote_bad_q <= ucie_pkg::popcnt_lanes(sbd[ucie_pkg::N_PHY-1:0]) > 5'(ucie_pkg::N_SPARE);
          tx_mask_o    <= sbd[ucie_pkg::N_PHY-1:0];
        end
        if (ev_mask_rsp) got_mask_rsp <= 1'b1;
        if (ev_act_req)  got_act_req  <= 1'b1;
        if (ev_act_rsp)  got_act_rsp  <= 1'b1;
        if (ev_rtr_rsp)  got_rtr_rsp  <= 1'b1;
        if (ev_pm_rsp)   got_pm_rsp   <= 1'b1;
      end
      // (!entered: the trainer restarts on the entry cycle; its old
      //  'done' from the previous training is still visible there)
      if (state_q == ucie_pkg::LS_LANE_TRAIN && !entered && train_done_i && !train_done_q) begin
        train_done_q <= 1'b1;
        rx_mask_o    <= train_mask_i;
        rx_bad_q     <= ucie_pkg::popcnt_lanes(train_mask_i) > 5'(ucie_pkg::N_SPARE);
      end

      // ---------------- PM role / type
      if (state_q == ucie_pkg::LS_ACTIVE && state_n == ucie_pkg::LS_PM_DRAIN) begin
        pm_resp_role <= ev_pm_req;
        pm_type      <= ev_pm_req ? sbd[1:0] : lp_pm_req;
      end else if (state_q == ucie_pkg::LS_PM_DRAIN && ev_pm_req) begin
        pm_resp_role <= 1'b1;               // both asked: answer the partner
      end

      // ---------------- statistics
      // (counted one cycle after entering LANE_TRAIN, from registered state,
      //  so the next-state logic does not feed the 16-bit incrementer)
      if (entered && state_q == ucie_pkg::LS_LANE_TRAIN &&
          prev_q != ucie_pkg::LS_SBINIT && retrain_cnt_o != 16'hFFFF)
        retrain_cnt_o <= retrain_cnt_o + 1'b1;

      if (state_n == ucie_pkg::LS_LINKERROR && state_q != ucie_pkg::LS_LINKERROR) begin
        if (hs_timeout)                    err_cause_o <= 2'd1;
        else if (state_q == ucie_pkg::LS_SBINIT)     err_cause_o <= 2'd2;
        else                               err_cause_o <= 2'd3;
      end else if (state_q == ucie_pkg::LS_RESET) begin
        err_cause_o <= 2'd0;
      end
    end
  end

  // ------------------------------------------------------ datapath controls
  assign retry_srst_o    = (state_q == ucie_pkg::LS_RESET) || (state_q == ucie_pkg::LS_SBINIT);
  assign tx_en_o         = (state_q == ucie_pkg::LS_ACTIVE) || (state_q == ucie_pkg::LS_PM_DRAIN) ||
                           (state_q == ucie_pkg::LS_PM_WAIT);
  // In LINKINIT we start listening only once the partner has sent ACTIVE_REQ:
  // by then it has left LANE_TRAIN, so no training pattern is still in flight.
  assign rx_en_o         = tx_en_o || (state_q == ucie_pkg::LS_LINKINIT && got_act_req);
  assign packer_accept_o = (state_q == ucie_pkg::LS_ACTIVE) && (lp_pm_req == ucie_pkg::PM_NONE);
  assign retry_accept_o  = (state_q == ucie_pkg::LS_ACTIVE) || (state_q == ucie_pkg::LS_PM_DRAIN);
  assign replay_start_o  = entered && (state_q == ucie_pkg::LS_ACTIVE);
  assign train_mode_o    = (state_q == ucie_pkg::LS_LANE_TRAIN);
  assign train_start_o   = entered && (state_q == ucie_pkg::LS_LANE_TRAIN);

endmodule
