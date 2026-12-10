# Verification Plan: UCIe-style D2D Adapter

## 1. Strategy

* **DUT configuration:** two adapter instances (die A, die B) connected back to back through a
  behavioral PHY/channel model (`tb/phy/ucie_phy_channel.sv`).
* **Stimulus:** constrained-random 64-byte payloads on both protocol interfaces at the same time, with
  random payload patterns (random, all-0, all-1, 0xA5, incrementing) and random inter-flit gaps.
* **Checking:**
  * an **end-to-end scoreboard**: every payload accepted on one die is delivered on the
    other exactly once, in order, unchanged, and nothing is left in flight at end-of-test;
  * **SVA** on the retry, link state machine and FDI rules (`verification/sva/ucie_sva.sv`);
  * **directed checks** in tests (lane masks, error causes, expected events happened).
* **Error injection** through `ucie_ctrl`: CRC corruption (one-shot, random rate), flit drops
  (one-shot, random rate), stuck-at-0 lanes, sideband frame corruption, channel latency 1–31.
* **Closure:** 100% functional coverage, plus code coverage with a documented reason for every
  line that is not covered.

## 2. Feature → test → check → coverage

| # | Feature | Tests | Checks | Coverage |
|---|---|---|---|---|
| F1 | Flit packing/unpacking (2×32B ↔ 64B) | all | scoreboard data compare; `ap_lp_hold`, `ap_no_rx_overflow` | `traffic` (kinds × gaps) |
| F2 | CRC-16 generation/check | crc_err, ber, stress | scoreboard; `ap_deliver_needs_good_crc`, `ap_ignore_bad_hdr` | `retry_event:EV_CRC_ERR` |
| F3 | Sequence numbers / in-order delivery | all | `ap_seq_increment`, `ap_exp_seq_step`; scoreboard order | `retry_event:EV_SEQ_AHEAD/DUP` |
| F4 | NAK-triggered Go-Back-N replay | crc_err, ber, drop | `ap_nak_replays`, `ap_single_nak`, `ap_no_new_during_replay` | `replay_x_depth:EV_REPLAY_NAK@*` |
| F5 | Replay timeout (lost tail flit / lost NAK / lost ACK) | drop, cov_closure | scoreboard (no loss) | `replay_x_depth:EV_REPLAY_TMO@*` |
| F6 | Replay buffer flow control | stress, cov_closure | `ap_window_bound`, `ap_no_accept_when_full` | `tx_window_level`, `@full` bins |
| F7 | Pacing (RX unpacker never overflows) | all | `ap_data_pacing`, `ap_no_rx_overflow` | — |
| F8 | Link bring-up (SBINIT → LANE_TRAIN → LINKINIT → ACTIVE) | all | `ap_active_entry`, `ap_train_entry`; ctrl time-outs | `link_state`, `link_transition` |
| F9 | Parameter negotiation | param_mismatch | error cause = params | `link_error_cause:param_mismatch` |
| F10 | Retrain (protocol, remote, escalation) + replay after retrain | retrain, lane_repair, stress | scoreboard; retrain counter | `retrain_cause`, `EV_REPLAY_RTR@*` |
| F11 | Lane training + repair (≤ 2 spares) | lane_repair, stress, corner | lane masks checked; `ap_lanes_repairable` | `lane_repair_count`, `lane_repair_position` |
| F12 | Unrepairable link → LINKERROR + recovery | lane_fail, corner | error cause = lanes / time-out | `link_error_cause` |
| F13 | L1 / L2 entry and exit (initiator / responder / both) | pm, sb_err, stress, corner | `ap_lowpower_entry`, `ap_quiet_in_lp`; scoreboard across PM | `power_mgmt` |
| F14 | Sideband messaging + parity + re-send robustness | sb_err, corner | link still comes up; `ap_req_spacing` | `sideband_opcode` (incl. PARITY_ERROR) |
| F15 | Link disable / reset | smoke, lane_fail, param_mismatch | `ap_disable_resets` | `ACTIVE->RESET`, `LINKERROR->RESET`, `L2->RESET` |
| F16 | Handshake time-outs, PM abort, escalation during PM drain | corner | scoreboard; expected states | `SBINIT->LINKERROR`, `PM_WAIT->ACTIVE` |

## 3. Results (Verilator, 3 seeds)

* Regression: 13 tests × 3 seeds = **39/39 pass** ([`results/regression_summary.txt`](results/regression_summary.txt)).
* Functional coverage: **95/95 bins = 100%** ([`results/functional_coverage.md`](results/functional_coverage.md)).
* Code coverage (RTL): **96.6% line, 96.3% branch, 71.0% toggle** ([`results/code_coverage.md`](results/code_coverage.md)).

## 4. Code-coverage waivers

| Location | Reason |
|---|---|
| `ucie_lsm` `PM_WAIT` escalation branch | Unreachable: `PM_WAIT` is entered only after `PM_DRAIN` has guaranteed zero outstanding flits, so no replay can escalate. Kept as a defensive path. |
| `ucie_lsm` `LINKINIT` on partner `RETRAIN_REQ` | Needs the partner to reach ACTIVE, fail and retrain inside one sideband round-trip. Kept for robustness. |
| `ucie_lsm` `default:` state | Illegal-state recovery; not reachable from legal states. |
| `ucie_retry_tx` "replay finished because everything was ACKed" | Defensive: a replay always starts with at least one outstanding flit. |
| Toggle in `ucie_sb_tx` / `ucie_lsm` | Reserved sideband bits and counter MSBs are constant by design. |

## 5. Bugs found

See README §3.4: stale handshake flags skipping retraining, a set/clear race that lost the L2
remote wake (deadlock), spurious CRC errors from enabling RX too early, and the lane-remap area
blow-up.
