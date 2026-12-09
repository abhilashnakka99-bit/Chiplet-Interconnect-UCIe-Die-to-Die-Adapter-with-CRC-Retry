# UCIe 1.1 Die-to-Die Adapter Research Project

A staged SystemVerilog implementation of a **selected UCIe 1.1 Streaming Protocol, Format 2, retry-enabled adapter subset**. It separates synthesizable adapter logic, verification-only models, directed SystemVerilog tests, an optional UVM formatter smoke environment, and an OpenLane 2 flow.

> This is an educational/research RTL project. It is not UCIe-certified and does not claim full standards compliance. Sideband transport, PHY, link training, lane remapping, PDS insertion, and retry scheduling are bounded models; see [project scope](docs/project_scope.md).

## Tools
- SystemVerilog RTL
- Verilator for lint, assertions and directed simulation
- Python 3 for an independent CRC bit-serial model
- Optional IEEE UVM 2020-3.2 smoke test (requires compatible Verilator release and UVM sources)
- OpenLane 2 + SkyWater Sky130A
- Windows + WSL2 (user development environment)

## Run regression
From the repository root:

```bash
verilator --version
python3 --version
make python-test
make lint
make sim
```

`make all` runs Python reference tests, Verilator lint, and all directed SystemVerilog tests. The optional UVM test is a separate target and is not a complete adapter-level UVM environment.

## Project layout

```text
rtl/                  Synthesizable adapter and bounded control modules
tb/unit/              Self-checking SystemVerilog testbenches
tb/uvm/               Optional formatter-level UVM smoke environment
tests/                Python CRC model and unit tests
docs/                 Architecture, spec mapping, scope and verification plan
openlane/             OpenLane 2 Sky130A configuration
.github/workflows/    Verilator/Python CI regression
Makefile              Local lint, simulation, Python, UVM and OpenLane targets
```

## Functional inventory

| Block | Responsibility | Status |
|---|---|---|
| `ucie_flit_header_encoder` | Format 2 DATA/NOP/ACK/NAK header fields and NAK sequence encoding | Implemented subset |
| `ucie_flit_formatter` | 68-byte logical flit assembly and elastic ready/valid buffer | Implemented |
| `ucie_crc16_gen` / `ucie_crc16_check` | CRC-16 generator and checker for 66-byte header+payload message zero-extended to 128 bytes | Implemented; official golden cross-check pending |
| `ucie_ack_nak_decoder` | ACK/NAK decode and NAK sequence normalization | Implemented subset |
| `ucie_tx_replay_buffer` | Bounded FIFO, cumulative ACK removal and simplified go-back-N replay | Educational subset |
| `ucie_pds_controller` | PDS marker header and zero-padding/chunk calculation | Control helper only; not stream inserter |
| `ucie_seq_counter` | Non-zero 8-bit sequence allocator | Implemented |
| `ucie_link_fsm` | High-level RESET/SBINIT/MBINIT/MBTRAIN/LINKINIT/ACTIVE/L1/L2/PHYRETRAIN/TRAINERROR states | Abstract state model |
| `ucie_sideband_channel` | Bidirectional one-entry ready/valid packet transport | Transport model only |
| `ucie_behavioral_phy` | Digital backpressure, bit corruption and drop injection | Behavioral model only |
| `ucie_lane_remap_16` | 16-lane permutation and duplicate-map detection | Generic primitive |
| `ucie_tx_adapter_top` | DATA/NOP header + CRC + formatter + replay integration | Integrated TX subset |

## Optional UVM smoke test

Set `UVM_HOME` to an IEEE UVM source tree containing `src/uvm_pkg.sv` and `src/uvm_macros.svh`, then run:

```bash
make uvm
```

The included UVM environment exercises only the formatter boundary. It is not a complete UVM environment for every adapter block, and coverage closure has not been achieved.

## OpenLane 2 / Sky130A

```bash
openlane openlane/config.json
```

The physical-design target is the synthesizable TX adapter slice. Testbench, UVM, Python reference code, and behavioral PHY models are excluded from the OpenLane source list. The 100 ns clock constraint is an exploratory digital implementation target, not a UCIe lane-rate claim.

## CRC mapping

For a regular 68-byte Format 2 flit, the CRC message is the 2-byte header plus 64-byte protocol payload (66 bytes), zero-extended to 128 bytes. CRC output bytes are not included in the message being checked. Byte and bit ordering are documented in [spec mapping](docs/spec_mapping.md).

## Validation status

- Python bit-serial reference and mask tests: passed locally (5 tests).
- Verilator lint and directed SV simulations: pending execution in WSL2 or CI.
- Direct comparison against the specification attachment `crc_gen.vs`: pending.
- OpenLane synthesis through routing and GDS: pending in the user's WSL2 environment.
- Full UVM adapter environment, complete retry scheduler, PDS stream insertion, sideband framing/CRC/credits, detailed PHY training and full FDI/RDI integration: not included in this milestone.

Use the wording **"UCIe 1.1-inspired selected adapter subset"**. Do not claim "fully UCIe compliant", "verified UCIe IP", or silicon/PHY interoperability.
