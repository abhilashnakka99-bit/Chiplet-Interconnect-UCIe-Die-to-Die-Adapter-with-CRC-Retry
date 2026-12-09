# Verification plan

## Automated local regression

`make all` runs:

1. Python CRC reference tests.
2. Verilator lint for the TX integration, RX checker, link FSM, and ACK/NAK decoder.
3. Directed SystemVerilog simulations for CRC/formatter/RX gating, retry buffer, control models, and integrated TX top.

## Directed scenarios currently represented

- Format 2 DATA header and payload packing.
- CRC reference vector for the selected header/payload and a bit-corrupted flit.
- CRC error gating at the RX payload boundary.
- Output backpressure stability and formatter consume behavior.
- ACK/NAK header encode/decode, including N=1 NAK wrap encoding.
- Replay queue enqueue, full/overflow backpressure, same-cycle cumulative ACK plus enqueue, go-back-N replay, and final cumulative ACK.
- Abstract link progression, sleep/wake/retrain/error recovery.
- PDS marker/header and padding/chunk count at two alignment offsets.
- Abstract sideband transport in both directions.
- PHY bit-mask corruption and packet drop injection.
- Lane permutation identity and duplicate mapping detection.
- Sequence allocator increment.
- Integrated DATA flit/CRC/replay path.

## SVA

Assertions are embedded in synthesizable RTL under `ifndef SYNTHESIS`. They currently cover formatter output stability under backpressure, RX CRC error gating, replay queue occupancy bounds, and a high-level ACTIVE transition guard. These are local safety properties, not a complete formal proof of UCIe behavior.

## Optional UVM

`tb/uvm` contains a formatter-level UVM smoke environment with sequence item, sequence, driver, monitor, scoreboard, functional coverage subscriber, agent, and environment. It has not been compiled in this environment and is not the complete adapter UVM environment. It requires a compatible Verilator/UVM combination and should be treated as experimental until its `make uvm` run passes.

## Remaining verification work

- Direct comparison to the official `crc_gen.vs` source.
- Randomized CRC and full-flit tests under multiple legal header combinations.
- Replay pointer/sequence wrap and queue occupancy corner cases.
- NAK during replay and output backpressure; ACK/NAK ordering and malformed header handling.
- PDS insertion into a continuous stream and interaction with alignment.
- Sideband protocol packet fields and retry/error behavior.
- Training FSM transition coverage and illegal transition assertions.
- UVM coverage expansion across the complete adapter; functional coverage closure.
- OpenLane PPA/DRC/LVS reports for the selected physical-design target.
