# UCIe 1.x Die-to-Die Adapter with Flit-Mode CRC/Replay, Link State Machine and Streaming Protocol Interface

A synthesizable SystemVerilog **Die-to-Die (D2D) Adapter** inspired by the UCIe 1.x
(Universal Chiplet Interconnect Express) specification, verified with a full
**UVM environment**: end-to-end scoreboard, error injection, SVA, functional coverage
and code coverage, closed to 100% functional coverage.

| | |
|---|---|
| **RTL** | 12 files, ~1.7k lines, synthesizable (Yosys/OpenROAD-clean) |
| **Verification plan** | [`verification/verification_plan.md`](verification/verification_plan.md) |
| **Testbench** | UVM: 2 agents, 2 link monitors, scoreboard, coverage collector, behavioral PHY with error injection, 13 tests (~2.3k lines) |
| **Regression** | 13 tests × 3 seeds = **39 runs, 39 pass** |
| **Functional coverage** | **100%** (95/95 bins in 12 coverage groups) |
| **Code coverage (RTL)** | **96.6% line, 96.3% branch**, 71.0% toggle |
| **Assertions** | 23 SVA properties + 9 cover properties, bound to 4 RTL blocks |
| **Stress test** | 5,000 flits with 423 corrupted and 104 dropped flits, 10 retrains and one lane repaired mid-traffic: **0 lost, 0 duplicated, 0 reordered** |
| **Synthesis** | ~56k generic cells, ~12k flip-flops (8.2k in the replay buffer) |

> **Spec note.** This is an educational implementation *inspired by* UCIe 1.x. Field
> layouts, message codes and the training sequence are simplified and are **not**
> bit-accurate to the specification. See [Simplifications](#simplifications-vs-the-ucie-spec).

---

## 1. What a D2D adapter does

A chiplet package connects dies with UCIe. Each die has three layers:

```
 Protocol layer (PCIe / CXL / streaming)      <- "what" is sent
        |  FDI  (Flit-aware D2D Interface)
 Die-to-Die Adapter   <== THIS PROJECT        <- reliable delivery + link management
        |  RDI  (Raw D2D Interface)
 Physical layer (lanes, sideband, AFE)        <- "how" bits cross the package
```

The adapter turns a raw, occasionally-erroneous wire into a reliable link:
* **packs** protocol data into **68-byte flits** (2B header + 64B payload + 2B CRC);
* **detects** errors with **CRC-16** and **recovers** with **ACK/NAK + replay**;
* **brings the link up, retrains it, and puts it into L1/L2 low power**, coordinating
  with the partner die over a separate **sideband** channel.

This project also includes a simplified logical-PHY slice (lane training + lane repair).
In real UCIe those belong to the physical layer.

## 2. Architecture

```mermaid
flowchart TB
  subgraph PROTO[Protocol layer - FDI-like]
    LPV[lp_valid/lp_data 32B]:::io
    PLV[pl_valid/pl_data 32B]:::io
  end
  LPV --> PK[tx_packer<br/>2x32B -> 64B]
  PK --> RTX[retry_tx<br/>seq numbers, replay buffer,<br/>CRC gen, ACK/NAK piggyback]
  RTX --> RMT[lane_remap_tx<br/>16 logical -> 18 physical]
  RMT --> MUX{train?}
  TR[lane_trainer<br/>pattern gen/check] --> MUX
  MUX --> PHYTX[mainband TX 18 lanes x 34b]:::io
  PHYRX[mainband RX]:::io --> RMR[lane_remap_rx] --> RRX[retry_rx<br/>CRC check, seq check]
  PHYRX --> TR
  RRX -->|in-order payload| UP[rx_unpacker<br/>64B -> 2x32B] --> PLV
  RRX -- "partner ACK/NAK" --> RTX
  RRX -- "ACK/NAK to send" --> RTX
  LSM[link state machine] <--> SB[sideband tx/rx<br/>64-bit messages]
  SB <--> SBW[sideband wires]:::io
  LSM -.-> RTX
  LSM -.-> RRX
  LSM -.-> PK
  LSM -.-> TR
  classDef io fill:#eef,stroke:#88a
```

| File | Block | What it does |
|---|---|---|
| `rtl/ucie_pkg.sv` | package | widths, encodings, CRC function, sideband message builder |
| `rtl/ucie_tx_packer.sv` | flit packing | two 32B FDI beats → one 64B payload (valid/ready) |
| `rtl/ucie_rx_unpacker.sv` | flit unpacking | 64B payload → two 32B beats (no back-pressure, like FDI) |
| `rtl/ucie_crc16.sv` | CRC | combinational CRC-16 over 528 bits (header + payload) |
| `rtl/ucie_retry_tx.sv` | retry TX | sequence numbers, 16-entry replay buffer, Go-Back-N replay on NAK / timeout / retrain, escalation |
| `rtl/ucie_retry_rx.sv` | retry RX | CRC + sequence check, in-order delivery, ACK / NAK / duplicate handling |
| `rtl/ucie_lsm.sv` | link state machine | RESET → SBINIT → LANE_TRAIN → LINKINIT → ACTIVE, RETRAIN, PM_DRAIN/PM_WAIT → L1/L2, LINKERROR |
| `rtl/ucie_sb_tx.sv` / `ucie_sb_rx.sv` | sideband | 4-deep message FIFO, serializer / deserializer, parity check |
| `rtl/ucie_lane_trainer.sv` | lane test | per-lane toggling pattern, tolerant error counting, bad-lane mask |
| `rtl/ucie_lane_remap.sv` | lane repair | shift-around remap onto up to 2 spare lanes (3:1 muxes) |
| `rtl/ucie_d2d_adapter.sv` | top | wires everything, status counters |

### 2.1 68-byte flit

```
 bit 543 ....... 528 | 527 ................... 16 | 15 ...... 0
     [  CRC-16     ] | [    64-byte payload     ] | [ header ]

 header: [15:14] type (NOP/DATA) [13:12] ack cmd (none/ACK/NAK)
         [11:6]  seq number      [5:0]   ack seq
```
CRC-16, polynomial 0x1F053 (the CXL/UCIe 68B flit CRC; check this against the spec
revision you cite), MSB-first, init 0xFFFF.

### 2.2 Retry protocol (Go-Back-N)

* Every DATA flit carries a 6-bit sequence number and stays in the **replay buffer** (16 entries) until ACKed.
* ACK/NAK for the *other* direction are **piggy-backed** in every flit header. When there is no data, NOP flits carry them.
* The receiver delivers **only** the flit with the expected sequence number `E`:

| Received | Action |
|---|---|
| bad CRC | drop; send `NAK(E)` (once per error episode) |
| `seq == E` | deliver, `E++`, send `ACK(seq)` |
| `seq > E` (a flit was lost) | drop; send `NAK(E)` (once) |
| `seq < E` (replayed duplicate) | drop; re-send `ACK(E-1)` in case the ACK was lost |

* The sender replays from `E` on NAK, from the oldest un-ACKed flit on **timeout** (lost
  NAK, or lost tail flit), and after every **retrain**.
* If 4 replays in a row make no progress (e.g. a dead lane), it **escalates**: the link
  retrains, re-tests the lanes and repairs the bad one.
* 64 sequence numbers > 2 × 16-entry window, so a duplicate can never be confused with new data.
* **Pacing:** at most one DATA flit every 2 cycles, which is exactly the rate the
  no-back-pressure RX unpacker can drain.

```mermaid
sequenceDiagram
  participant A as Die A retry_tx
  participant B as Die B retry_rx
  A->>B: DATA seq=5
  A-xB: DATA seq=6 (CRC error)
  A->>B: DATA seq=7
  Note over B: seq 6 bad CRC -> NAK(6) once, then seq 7 dropped (7 > E=6)
  B->>A: NOP hdr: NAK(6)
  A->>B: replay DATA seq=6
  A->>B: replay DATA seq=7
  B->>A: ACK(7)
```

### 2.3 Link state machine

```mermaid
stateDiagram-v2
  [*] --> RESET
  RESET --> SBINIT: lp_state_req
  SBINIT --> LANE_TRAIN: PARAM REQ/RSP ok
  SBINIT --> LINKERROR: caps mismatch / timeout
  LANE_TRAIN --> LINKINIT: lane masks exchanged
  LANE_TRAIN --> LINKERROR: >2 bad lanes / timeout
  LINKINIT --> ACTIVE: ACTIVE REQ/RSP
  ACTIVE --> RETRAIN: escalation / lp_retrain_req
  ACTIVE --> LANE_TRAIN: partner RETRAIN_REQ
  RETRAIN --> LANE_TRAIN: RETRAIN_RSP
  ACTIVE --> PM_DRAIN: lp_pm_req / partner PM_REQ
  PM_DRAIN --> PM_WAIT: drained (initiator)
  PM_DRAIN --> L1: drained (responder)
  PM_WAIT --> L1: PM_RSP
  PM_DRAIN --> L2
  PM_WAIT --> L2
  PM_WAIT --> ACTIVE: timeout (abort)
  L1 --> RETRAIN: lp_wake_req
  L1 --> LANE_TRAIN: partner RETRAIN_REQ
  L2 --> SBINIT: partner PARAM_REQ (remote wake)
  LINKERROR --> RESET: lp_state_req = 0
```

Every handshake is a **symmetric REQ/RSP** over the sideband. Each side re-sends its REQ
every 512 cycles, answers every REQ it receives, and leaves the state only when it holds
*both* the partner's REQ and the partner's RSP. This makes the link bring-up robust to
corrupted sideband messages (verified in `ucie_sb_err_test`).

| Sideband opcode | Use |
|---|---|
| `PARAM_REQ/RSP` (01/02) | capability exchange (68B flit, retry) |
| `MASK_REQ/RSP` (03/04) | swap measured bad-lane masks (lane repair) |
| `ACTIVE_REQ/RSP` (05/06) | final "ready for flits" handshake |
| `RETRAIN_REQ/RSP` (07/08) | retrain coordination |
| `PM_REQ/RSP` (09/0A) | L1 / L2 entry |

### 2.4 Lane repair

Each die tests all 18 physical lanes (16 + 2 spares) with a toggling per-lane pattern. It
sends its **RX bad-lane mask** to the partner, which then **shifts** its TX logical lanes
around the bad ones. With at most 2 repairs, logical lane *i* can only land on physical
lane *i*, *i+1* or *i+2*, so the remap is a small 3:1 mux per lane.

## 3. Verification

```mermaid
flowchart LR
  subgraph ENV[UVM env]
    AGA[fdi_agent A<br/>seqr/driver/monitor]
    AGB[fdi_agent B]
    LMA[link_monitor A]
    LMB[link_monitor B]
    SB[scoreboard<br/>A->B and B->A queues]
    COV[coverage<br/>covergroups + portable bins]
    CTRL[ctrl<br/>link + error-injection API]
  end
  AGA <--> DUTA[adapter A]
  AGB <--> DUTB[adapter B]
  DUTA <--> CH[behavioral PHY / channel<br/>bit errors, drops, stuck lanes,<br/>latency, sideband corruption] <--> DUTB
  AGA & AGB --> SB
  LMA & LMB & AGA & AGB --> COV
  CTRL --> CH
  CTRL --> DUTA & DUTB
  SVA[SVA checkers<br/>bound into RTL] -.-> DUTA & DUTB
```

**End-to-end scoreboard.** Every payload accepted on one die must come out of the other
**exactly once, in order, unchanged**, whatever errors are injected. The scoreboard does
not need to model the retry protocol, which makes it simple and very strong. At
end-of-test both queues must be empty (nothing lost).

**Error injection** (behavioral channel, controlled from tests through `ucie_ctrl`):
one-shot CRC corruption, random per-flit bit-error rate, one-shot and random flit drops,
stuck-at-0 physical lanes, sideband frame corruption, variable latency (1–31 cycles).

### 3.1 Tests

| Test | What it proves |
|---|---|
| `ucie_smoke_test` | clean bring-up, bidirectional traffic, link reset and re-init |
| `ucie_crc_err_test` | 60 injected CRC errors → NAK → replay, no loss |
| `ucie_ber_test` | 3% of flits corrupted (1–3 random bits) in both directions |
| `ucie_drop_test` | dropped flits → sequence-gap NAK; sparse traffic → replay **timeout** |
| `ucie_retrain_test` | A-, B- and simultaneously-requested retrains mid-traffic, replay after retrain |
| `ucie_lane_repair_test` | dead lanes at power-up and **mid-traffic** → escalation → retrain → repair |
| `ucie_lane_fail_test` | 3 dead lanes (> 2 spares) → LINKERROR; repair and recover |
| `ucie_param_mismatch_test` | incompatible capabilities → LINKERROR on both dies; recover |
| `ucie_pm_test` | L1 (initiator/responder, both at once, during traffic), L2 + remote wake |
| `ucie_sb_err_test` | corrupted sideband frames during bring-up, retrain and PM |
| `ucie_stress_test` | long channel (24 cycles), BER + drops + random retrains, PM, sideband errors, a dead lane |
| `ucie_cov_closure_test` | directed scenarios for holes found by coverage |
| `ucie_corner_test` | handshake time-outs, PM abort, lane death while draining for L1 |

### 3.2 Assertions (SVA, `verification/sva/ucie_sva.sv`)

Bound into the RTL with `bind`, so the RTL stays clean. Examples:
* replay buffer never exceeds its depth; no new data accepted when full;
* never two DATA flits back-to-back (pacing), so the RX unpacker can never overflow;
* new flits get `seq+1`; a NAK always starts a replay; no new data during a replay;
* data is delivered only from a flit with good CRC, and the expected seq advances by one;
* at most one NAK per error episode; ACK/NAK fields of corrupted flits are never used;
* `ACTIVE` is entered only via `LINKINIT` (or a PM abort); `L1/L2` only via the PM handshake;
* no mainband traffic in L1/L2; never more bad lanes than spares while ACTIVE;
* FDI rule: `lp_data` held stable while `lp_valid && !pl_trdy`.

### 3.3 Coverage

Functional coverage model (`tb/env/ucie_coverage.svh`), 12 groups, 95 bins, **100% closed**:
link states, 21 state transitions, retry events, replay-cause × replay-buffer-depth cross,
TX window level, lane-repair count and position, all sideband opcodes + parity errors,
L1/L2 × initiator/responder, retrain cause, link-error cause, payload patterns and gaps.
Full per-bin report: [`verification/results/functional_coverage.md`](verification/results/functional_coverage.md).

The model is written twice from the same sampling code:
1. **SystemVerilog covergroups** for Questa / VCS / Xcelium (UCDB/VDB merge);
2. a small **portable bin counter**, because open-source Verilator does not support
   covergroups yet. Each test writes `cov/<test>.cov`; `scripts/cov_merge.py` merges them.

Code coverage (Verilator line/branch/toggle, RTL only):
[`verification/results/code_coverage.md`](verification/results/code_coverage.md). The few uncovered lines
are defensive branches that can't be reached by construction (e.g. escalation in
`PM_WAIT`, which requires outstanding flits that `PM_DRAIN` already guarantees are zero).
Low toggle in `lsm`/`sb_tx` comes from constant fields (reserved sideband bits, counter MSBs).

### 3.4 Bugs found by the verification environment

These are real issues the environment caught while this project was built. They make good interview stories.

1. **Stale handshake flags skipped re-training.** On re-entering `LANE_TRAIN`, the next-state
   logic still saw the previous training's "done/mask received" flags for one cycle and
   jumped straight to `LINKINIT`. *Found by:* `ucie_retrain_test` hang. *Fix:* clear the
   flags on the clock edge that **enters** the state, not one cycle later.
2. **Lost remote wake from L2 (deadlock).** The `PARAM_REQ` that wakes a die from L2
   set a flag on the same edge that entering `SBINIT` cleared it. The partner then moved on
   and never resent it. *Found by:* `ucie_pm_test` → both dies hit LINKERROR.
   *Fix:* the set wins over the clear (ordering of nonblocking assignments).
3. **Spurious CRC errors on a clean link.** RX was enabled in `LINKINIT` while the partner was
   still sending its training pattern. *Found by:* non-zero CRC counters in the smoke test.
   *Fix:* listen in `LINKINIT` only after the partner's `ACTIVE_REQ`.
4. **Area blow-up in lane remap.** A generic "rank" crossbar synthesized to 104k muxes.
   Re-architected as 3:1 shift muxes (max 2 repairs): **168k → 56k cells**.
5. **Testbench insight: invisible stuck lane.** A stuck-at-0 on logical lane 0 is invisible
   while idle, because NOP flits are all-zero there. Real PHYs scramble the data, which avoids
   exactly this. The test now injects lane faults while data is flowing.
6. **Protocol insight from coverage closure.** After an ACK black-hole, the sender
   still holds delivered flits as "outstanding" until its replay timer fires and the
   receiver re-ACKs the duplicates. This is correct Go-Back-N behaviour, now covered by a directed test.

## 4. How to run

### 4.1 Free: Verilator (Linux/WSL, Verilator ≥ 5.04x)
```bash
./scripts/setup_uvm.sh                         # once: fetch UVM (chipsalliance/uvm-verilator)
make -C flow/sim build                              # ~3 min compile
make -C flow/sim run TEST=ucie_lane_repair_test SEED=7
make -C flow/sim run TEST=ucie_smoke_test PLUSARGS=+WAVES   # dumps flow/sim/out/waves.vcd (GTKWave)
./scripts/run_regression.sh                    # all tests x 3 seeds + coverage report
./scripts/run_codecov.sh                       # RTL line/branch/toggle coverage
```
Verilator needs a C++20 compiler and `z3` (for constrained random). Use `SEEDS="1 2 3 4 5"`
to widen the regression.

### 4.2 Free: EDA Playground (Questa / VCS / Xcelium in the browser)
```bash
python3 scripts/make_edaplayground.py   # -> flow/edaplayground/design.sv, testbench.sv
```
On edaplayground.com select **UVM 1.2** and a commercial simulator, paste the two files, and
set *Run options* to `+UVM_TESTNAME=ucie_pm_test`. Covergroups are active there.

### 4.3 Commercial simulators
`make -C flow/sim questa|vcs|xcelium TEST=...`. These targets were not run here (no licence in
the build environment), so expect small tool-specific tweaks.

### 4.4 Synthesis / OpenROAD
```bash
yosys -s flow/synth/synth_check.ys      # elaboration + lint (passes with Yosys 0.71)
yosys -s flow/synth/synth_generic.ys    # generic cell count
```
For place-and-route with OpenROAD-flow-scripts (Nangate45), see the header of
`flow/openroad/config.mk` (constraints in `constraints/ucie_d2d.sdc`). The design is I/O-limited (~1,850 pins), so the die is set to
1.4 mm × 1.4 mm. Add the post-route area, Fmax and power numbers to your resume once you run it.

## 5. Repository layout
```
rtl/                     synthesizable design (12 files) + rtl.f file list
tb/                      UVM testbench + tb.f file list
  top/                   tb_top (2 DUTs + channel + SVA binds), interfaces
  env/                   sequence items, FDI agent, link monitor, scoreboard, coverage, env + ctrl API
  seq/  tests/           sequences, base test, 13 tests
  phy/                   behavioral PHY/channel model with error injection
verification/
  verification_plan.md   features -> tests -> checks -> coverage
  sva/                   SystemVerilog assertions (bound into the RTL)
  results/               regression summary, functional + code coverage reports, example log
constraints/             SDC timing constraints
flow/
  sim/                   Makefile: Verilator / Questa / VCS / Xcelium
  synth/                 Yosys scripts + generic synthesis stats
  openroad/              OpenROAD-flow-scripts config (Nangate45)
  edaplayground/         flattened design.sv / testbench.sv for EDA Playground
scripts/                 regression, coverage merge, code-coverage report, UVM setup, EDA Playground export
```

**Beginner reading order:** `ucie_pkg.sv` → `ucie_tx_packer.sv` → `ucie_retry_tx.sv` →
`ucie_retry_rx.sv` → `ucie_lsm.sv` → `tb/top/tb_top.sv` → `ucie_fdi_agent.svh` →
`ucie_scoreboard.svh` → `ucie_base_test.svh` → `ucie_tests.svh`. Every file starts with a
plain-English header, and "BEGINNER NOTE" comments explain SystemVerilog/UVM concepts.

## Simplifications vs the UCIe spec
* Flit header layout, sideband packet format and opcodes are custom (real UCIe has defined
  opcode/msgcode/msginfo formats and different 68B header fields).
* CRC polynomial assumed to be 0x1F053. Verify against the spec revision you reference.
* One state machine combines the adapter's link-state handshakes and the PHY training flow
  (real UCIe: separate RDI/FDI state machines and the PHY LTSM with MBINIT/MBTRAIN sub-states).
* Lane training is a pattern check, not the real MBINIT/MBTRAIN steps. Lane repair is a
  generic 16+2 shift scheme.
* Not implemented: scrambling, lane reversal, ARB/MUX, 256B flit formats, multiple modules,
  clock-domain crossing (single clock), register interface.
* The sideband is a 1-bit serial line at the core clock with parity (real: forwarded clock + data).

## Resume bullets
* Designed a synthesizable **UCIe-style Die-to-Die Adapter** in SystemVerilog: 68B flit
  packing/unpacking, **CRC-16 with Go-Back-N replay** (16-entry replay buffer, piggy-backed
  ACK/NAK, timeout and escalation), a **link state machine** (SBINIT → training → ACTIVE,
  retrain, L1/L2) and a **sideband** messaging path.
* Implemented **lane training and repair** onto 2 spare lanes. Re-architected the remap as
  3:1 shift muxes, cutting synthesized area **3× (168k → 56k cells)**. Yosys/OpenROAD-ready.
* Built a **UVM** environment with an end-to-end scoreboard and a behavioral PHY injecting bit
  errors, flit drops, stuck lanes and sideband corruption. 13 tests, **39/39 seeded runs pass**,
  zero data loss under 400+ corrupted flits per run.
* Closed **100% functional coverage** (95 bins: state transitions, replay-cause × buffer-depth
  crosses, lane-repair positions, PM roles) and **96.6% line / 96.3% branch code coverage**,
  with **23 SVA** checks on retry and handshake rules. The environment exposed and drove fixes
  for 3 protocol bugs (state-machine race, L2 wake-up deadlock, spurious CRC errors).

## Interview prep: questions you should be able to answer
* *Why Go-Back-N rather than selective repeat?* Simpler RX (no reorder buffer). Errors are
  rare at UCIe BERs, so resending a few extra flits costs little.
* *Why 6-bit sequence numbers with a 16-entry buffer?* The sequence space must exceed twice the window,
  so the RX can tell an old duplicate from a new flit (modulo compare).
* *Why NAK only once?* Avoids NAK storms. A lost NAK or a corrupted replay is recovered by the replay timer.
* *Why pace DATA flits?* FDI RX has no back-pressure. Pacing bounds the arrival rate to what
  the 2-beat unpacker can drain, and an SVA proves it never overflows.
* *How do both dies agree on the lane map?* Each measures its own RX lanes and sends the mask
  over the sideband. The partner's TX remaps with that same mask.
* *Why doesn't the scoreboard model errors?* It checks the end-to-end contract
  (exactly-once, in-order). Any retry bug shows up as a loss, duplicate or mismatch.
* *What would you add next?* Scrambling, 256B flits, CDC between FDI and RDI clocks, formal
  proof of the retry invariants (SymbiYosys), and real OpenROAD PPA numbers.
