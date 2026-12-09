# Project scope and completion criteria

## Target

A student/research RTL implementation of a defined subset of the UCIe 1.1 Die-to-Die Adapter, using SystemVerilog, Verilator, OpenLane 2, and SkyWater Sky130A. The selected functional data format is the 68-byte Streaming Protocol Format 2 with retry-enabled header fields.

This is not UCIe-certified and must not be presented as full standards compliance. Each module is classified as an implementation, an abstract model, or a planned feature.

## Included in this milestone

- Regular Format 2 header encoding for DATA/NOP and ACK/NAK control values.
- 68-byte logical flit formatting with atomic ready/valid buffering.
- CRC-16 generator/checker using spec-documented polynomial, initialization, bit order, and 128-byte message padding. Direct comparison against the spec's `crc_gen.vs` golden attachment remains open.
- RX CRC gating and error indication.
- Bounded replay FIFO with cumulative ACK and simplified go-back-N NAK behavior.
- PDS header and padding calculator (not stream inserter/serializer).
- Non-zero sequence allocator.
- High-level link FSM abstraction, abstract sideband transport, behavioral error-injection channel, and generic lane-remap primitive.
- Unit tests, CRC Python model, basic SVA, optional formatter-level UVM smoke environment, and OpenLane config.

## Explicitly not included / not yet complete

- Full UCIe protocol layer or complete FDI/RDI interface timing and semantics.
- Complete retry controller, all timeout/replay sequencing rules, idle/NOP insertion, full flow control, randomized state-machine coverage, and all sequence-wrap cases.
- PDS byte-stream insertion/serialization and alignment integration into a live TX path.
- Sideband packet framing, sideband CRC, arbitration, credit handling, and complete parameter exchange.
- Detailed MBINIT/MBTRAIN substate logic, parameter negotiation rules, electrical training, and full retrain/recovery behavior.
- Analog/high-speed PHY, lane deskew, repair negotiation, retimer paths, BER/jitter, and physical lane implementation.
- Full UVM agent/scoreboard coverage of every module, protocol error injection, functional coverage closure, and regression dashboards.
- UCIe specification golden CRC attachment comparison and complete formal proof.

## Completion gates before calling this release complete

1. Verilator lint exits successfully without unexplained warnings.
2. All directed SystemVerilog simulations pass in local WSL2 and CI.
3. CRC implementation is compared directly against the UCIe 1.1 `crc_gen.vs` golden reference, with reproducible reference vectors committed.
4. Replay buffer receives randomized and directed tests for full/empty, wrap, cumulative ACK, NAK during replay, and downstream stall cases.
5. OpenLane completes synthesis through routing for the stated Sky130A configuration; report area, timing, utilization, and any DRC/LVS status accurately.
6. README and report distinguish implemented RTL from abstract behavior and omitted UCIe features.

## Naming rule

Use “UCIe 1.1-inspired selected adapter subset” or “UCIe 1.1 Format 2 adapter research implementation”. Do not use “fully UCIe compliant”, “verified UCIe IP”, or imply silicon/PHY interoperability.
