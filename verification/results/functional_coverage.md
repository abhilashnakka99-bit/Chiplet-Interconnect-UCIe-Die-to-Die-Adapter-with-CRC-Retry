# Functional coverage report

Merged from 39 test runs.  **Total: 95/95 bins = 100.0%**

| Coverage group | Covered | % |
|---|---|---|
| link_state | 11/11 | 100.0% |
| link_transition | 21/21 | 100.0% |
| retry_event | 8/8 | 100.0% |
| replay_x_depth | 12/12 | 100.0% |
| tx_window_level | 5/5 | 100.0% |
| lane_repair_count | 4/4 | 100.0% |
| lane_repair_position | 4/4 | 100.0% |
| sideband_opcode | 11/11 | 100.0% |
| power_mgmt | 4/4 | 100.0% |
| retrain_cause | 4/4 | 100.0% |
| link_error_cause | 3/3 | 100.0% |
| traffic | 8/8 | 100.0% |

## link_state

| Bin | Hits | Hit by |
|---|---|---|
| `RESET` | 27 | corner, lane_fail, param_mismatch, pm, smoke |
| `SBINIT` | 111 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `LANE_TRAIN` | 262 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `LINKINIT` | 256 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `ACTIVE` | 259 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `RETRAIN` | 86 | corner, cov_closure, lane_repair, pm, retrain, sb_err, stress |
| `PM_DRAIN` | 81 | corner, pm, sb_err, stress |
| `PM_WAIT` | 48 | corner, pm, sb_err, stress |
| `L1` | 60 | corner, pm, sb_err, stress |
| `L2` | 12 | pm |
| `LINKERROR` | 15 | corner, lane_fail, param_mismatch |

## link_transition

| Bin | Hits | Hit by |
|---|---|---|
| `RESET->SBINIT` | 105 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `SBINIT->LANE_TRAIN` | 102 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `LANE_TRAIN->LINKINIT` | 256 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `LINKINIT->ACTIVE` | 256 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `ACTIVE->RETRAIN` | 53 | cov_closure, lane_repair, retrain, sb_err, stress |
| `ACTIVE->LANE_TRAIN` | 41 | cov_closure, lane_repair, retrain, sb_err, stress |
| `RETRAIN->LANE_TRAIN` | 86 | corner, cov_closure, lane_repair, pm, retrain, sb_err, stress |
| `ACTIVE->PM_DRAIN` | 81 | corner, pm, sb_err, stress |
| `PM_DRAIN->PM_WAIT` | 48 | corner, pm, sb_err, stress |
| `PM_DRAIN->L1` | 24 | corner, pm, sb_err, stress |
| `PM_WAIT->L1` | 36 | corner, pm, sb_err, stress |
| `PM_DRAIN->L2` | 6 | pm |
| `PM_WAIT->L2` | 6 | pm |
| `L1->RETRAIN` | 30 | corner, pm, sb_err, stress |
| `L1->LANE_TRAIN` | 30 | corner, pm, sb_err, stress |
| `L2->SBINIT` | 6 | pm |
| `SBINIT->LINKERROR` | 9 | corner, param_mismatch |
| `LANE_TRAIN->LINKERROR` | 6 | lane_fail |
| `LINKERROR->RESET` | 15 | corner, lane_fail, param_mismatch |
| `ACTIVE->RESET` | 6 | smoke |
| `L2->RESET` | 6 | pm |

## retry_event

| Bin | Hits | Hit by |
|---|---|---|
| `EV_CRC_ERR` | 2496 | ber, corner, crc_err, lane_repair, stress |
| `EV_SEQ_AHEAD` | 3295 | ber, corner, crc_err, drop, lane_repair, retrain, stress |
| `EV_SEQ_DUP` | 6836 | ber, cov_closure, crc_err, drop, lane_repair, retrain, sb_err, stress |
| `EV_NAK_SENT` | 1051 | ber, corner, crc_err, drop, lane_repair, retrain, stress |
| `EV_REPLAY_NAK` | 1001 | ber, corner, crc_err, drop, lane_repair, retrain, stress |
| `EV_REPLAY_TMO` | 89 | ber, corner, cov_closure, drop, lane_repair, stress |
| `EV_REPLAY_RTR` | 68 | corner, cov_closure, lane_repair, retrain, sb_err, stress |
| `EV_ESCALATE` | 10 | corner, lane_repair, stress |

## replay_x_depth

| Bin | Hits | Hit by |
|---|---|---|
| `EV_REPLAY_NAK@one` | 9 | ber |
| `EV_REPLAY_NAK@low` | 381 | ber, crc_err, drop, lane_repair, retrain, stress |
| `EV_REPLAY_NAK@high` | 381 | ber, corner, crc_err, drop, lane_repair, retrain, stress |
| `EV_REPLAY_NAK@full` | 230 | stress |
| `EV_REPLAY_TMO@one` | 20 | drop |
| `EV_REPLAY_TMO@low` | 3 | drop |
| `EV_REPLAY_TMO@high` | 4 | ber, cov_closure |
| `EV_REPLAY_TMO@full` | 62 | ber, corner, cov_closure, lane_repair, stress |
| `EV_REPLAY_RTR@one` | 3 | cov_closure |
| `EV_REPLAY_RTR@low` | 14 | retrain, sb_err |
| `EV_REPLAY_RTR@high` | 4 | retrain, stress |
| `EV_REPLAY_RTR@full` | 47 | corner, lane_repair, retrain, sb_err, stress |

## tx_window_level

| Bin | Hits | Hit by |
|---|---|---|
| `empty` | 1045 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `1-3` | 1996 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `4-7` | 27068 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `8-11` | 8728 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `12-15` | 12820 | ber, corner, cov_closure, lane_repair, retrain, sb_err, stress |

## lane_repair_count

| Bin | Hits | Hit by |
|---|---|---|
| `none` | 386 | ber, corner, cov_closure, crc_err, drop, lane_fail, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `one` | 42 | corner, lane_repair, stress |
| `two` | 12 | lane_repair |
| `too_many` | 6 | lane_fail |

## lane_repair_position

| Bin | Hits | Hit by |
|---|---|---|
| `lane0` | 3 | lane_repair |
| `low_1-7` | 51 | corner, lane_fail, lane_repair, stress |
| `high_8-15` | 15 | lane_fail, lane_repair |
| `spare_16-17` | 15 | lane_repair |

## sideband_opcode

| Bin | Hits | Hit by |
|---|---|---|
| `PARAM_REQ` | 228 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `PARAM_RSP` | 111 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `MASK_REQ` | 384 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `MASK_RSP` | 260 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `ACTIVE_REQ` | 259 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `ACTIVE_RSP` | 258 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `RETRAIN_REQ` | 91 | corner, cov_closure, lane_repair, pm, retrain, sb_err, stress |
| `RETRAIN_RSP` | 86 | corner, cov_closure, lane_repair, pm, retrain, sb_err, stress |
| `PM_REQ` | 181 | corner, pm, sb_err, stress |
| `PM_RSP` | 42 | corner, pm, sb_err, stress |
| `PARITY_ERROR` | 178 | corner, sb_err, stress |

## power_mgmt

| Bin | Hits | Hit by |
|---|---|---|
| `L1/initiator` | 36 | corner, pm, sb_err, stress |
| `L1/responder` | 24 | corner, pm, sb_err, stress |
| `L2/initiator` | 6 | pm |
| `L2/responder` | 6 | pm |

## retrain_cause

| Bin | Hits | Hit by |
|---|---|---|
| `escalation` | 7 | lane_repair, stress |
| `protocol_request` | 46 | cov_closure, retrain, sb_err, stress |
| `remote_request` | 44 | corner, cov_closure, lane_repair, retrain, sb_err, stress |
| `l1_exit` | 60 | corner, pm, sb_err, stress |

## link_error_cause

| Bin | Hits | Hit by |
|---|---|---|
| `timeout` | 6 | corner, lane_fail |
| `param_mismatch` | 6 | param_mismatch |
| `too_many_bad_lanes` | 3 | lane_fail |

## traffic

| Bin | Hits | Hit by |
|---|---|---|
| `kind:random` | 12000 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `kind:zeros` | 11700 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `kind:ones` | 8291 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `kind:alt` | 10007 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `kind:incr` | 9659 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `gap:back2back` | 20333 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `gap:1-3` | 29261 | ber, corner, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
| `gap:4+` | 2063 | ber, corner, cov_closure, crc_err, drop, lane_fail, lane_repair, param_mismatch, pm, retrain, sb_err, smoke, stress |
