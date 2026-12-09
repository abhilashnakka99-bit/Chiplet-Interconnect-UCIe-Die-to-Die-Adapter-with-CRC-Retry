# UCIe 1.1 Format 2 Die-to-Die Adapter Research Project

A SystemVerilog research implementation of a **selected UCIe 1.1 single-stack Streaming Protocol Format 2 adapter path**. The design includes continuous RDI byte-stream serialization, explicit/implicit PDS alignment, bounded retry/replay, sideband packet phases/parity/credits, selected FDI/RDI state bridging, and adapter-level UVM sources.

> This is an educational/research implementation, not UCIe-certified IP. It does not claim full protocol, PHY or electrical compliance. See the scope and spec-mapping documents for exact boundaries.

## Tools

- SystemVerilog RTL
- Verilator for lint, assertions and directed simulation
- Python 3 for mainband CRC reference model and tests
- IEEE 1800.2 UVM source environment (requires a supported UVM simulator)
- OpenLane 2 + SkyWater Sky130A configuration (physical-design execution intentionally excluded from this work)

## Run the directed regression

From the repository root:

```bash
verilator --version
python3 --version
make python-test
make lint
make sim
```

The make all target runs Python tests, Verilator lint and the complete directed RTL regression.

## Implemented functional blocks

| Block | Responsibility |
|---|---|
| ucie_flit_header_encoder | Format 2 DATA/NOP and ACK/NAK header fields |
| ucie_flit_formatter | 68-byte header + payload + CRC flit formatter |
| ucie_crc16_gen / ucie_crc16_check | Mainband CRC-16 generation and checking |
| ucie_rx_flit_checker | CRC gate and Protocol Layer payload extraction |
| ucie_pds_stream_tx | Continuous 68-byte RDI flit serializer, active/prefetch buffering, explicit and implicit PDS, byte alignment and 256-byte fill |
| ucie_rdi_stream_rx | PDS recognition, byte-stream flit reassembly, fill/NOP suppression |
| ucie_tx_replay_buffer | Bounded replay storage, cumulative ACK, go-back-N NAK/timeout replay |
| ucie_retry_timeout_ctrl | Flit-Time timeout, sticky replay request and 128-flit sequence-handshake retrain threshold |
| ucie_seq_counter | Non-zero sequence allocator; 255 wraps to 1 |
| ucie_sideband_opcode_decode | Selected sideband opcode classification |
| ucie_sideband_packet_codec | Sideband CP/DP parity and 32-bit payload normalization |
| ucie_sideband_packet_tx / ucie_sideband_packet_rx | 32-bit phase framing for header and optional data |
| ucie_sideband_credit_ctrl | Independent local sideband credit loop, 0..32 credits |
| ucie_fdi_rdi_state_bridge | Single-stack FDI/RDI common-state bridge |
| ucie_fdi_rdi_adapter | Integrated FDI payload / RDI byte-stream TX/RX path |
| ucie_lane_remap_16 | Generic 16-lane permutation and duplicate-map detection |
| ucie_behavioral_phy | Digital backpressure, corruption and drop injection model |

## PDS and stream alignment

The serializer sends adjacent 68-byte flits without inserting a gap. Since a flit is 68 bytes, the next flit starts four bytes later modulo a 64-byte transfer boundary. The explicit PDS path emits its two-byte marker, zero-pads to 64-byte alignment, sends at least 128 additional zero bytes, then adds further 64-byte zero chunks to end at a 256-byte transfer boundary. Retry/retrain uses an implicit PDS fill without the marker. The receiver suppresses PDS, fill and Adapter NOP traffic before the Protocol Layer path.

## Retry and sequence management

The replay queue implements cumulative ACK retirement and go-back-N NAK replay. The timeout controller accepts an external Flit Time event, saturates its 9-bit counter, and requests replay from the oldest outstanding sequence at the configured threshold (default 375). Sequence-number handshake counts serialized flits; the transmitter generates NOP Flits when there is no payload and requests retraining at the configured threshold (default 128). The sequence allocator reserves zero and wraps 255 to 1.

## Sideband protocol integrity and credits

UCIe sideband uses **CP and DP parity**, not a sideband CRC. The packet codec computes and checks those parity fields. The opcode decoder chooses whether each packet has no data, 32-bit data or 64-bit data; the 64-bit header and optional data are serialized as 32-bit phases. Local FDI/RDI credits are a separate flow-control loop. The implementation charges register accesses/messages and bypasses local credit consumption for completion packets. The packet-header Cr bit is not used as the local credit-return signal.

## Adapter-level UVM environment

The optional UVM environment includes separate mainband and sideband agents, randomized sequences, drivers, monitors, expected/observed scoreboards, and functional coverage groups for sequence ranges, stack/state/byte-phase, sideband data width and credit occupancy.

Set UVM_HOME to an IEEE UVM 1800.2 source directory and use a simulator with class-based UVM support:

```bash
make uvm UVM_HOME=/path/to/uvm
```

UVM source is provided, but it must not be described as executed or coverage-closed until it has been compiled and run with a supported UVM simulator.

## Validation status and remaining limits

- Python CRC reference tests and mainband RTL-vs-model tests are included.
- Direct comparison with the official specification crc_gen.vs attachment remains pending.
- The directed SystemVerilog suite is run by GitHub Actions; see the latest workflow result for pass/fail status.
- The single-stack FDI/RDI bridge and digital mainband/sideband paths are bounded models. Full Adapter LSM timing, all sideband messages/credit guarantees, full retry corner cases, complete PHY training/deskew/lane repair, analog/electrical behavior, and full UCIe interoperability are not claimed.
- OpenLane synthesis/PPA/DRC/LVS execution is intentionally excluded here as requested.

Use the phrase **“UCIe 1.1-inspired selected adapter subset”**. Do not claim full UCIe compliance or certification.
