# Project scope
Student/research implementation of a selected UCIe 1.1 adapter subset using SystemVerilog, Verilator, OpenLane 2 and SkyWater Sky130A. Not UCIe-certified and not a claim of full standards compliance.

## Planned phases
1. Flit formatter (current): retry-enabled 68B Streaming Protocol Format 2 header, payload and ready/valid buffering.
2. CRC: specification-defined CRC-16 and message mapping, independently checked against reference vectors.
3. Retry: sequence numbers, replay storage, ACK/NAK, timeout and replay control.
4. Adapter control: capability negotiation and link state.
5. Sideband: bounded parameter/control message path.
6. Behavioral PHY: abstract mainband/sideband, error injection and retrain requests.
7. Verification: directed tests, SVA, UVM agents, scoreboard, coverage and regression.
8. Physical design: selected RTL blocks in OpenLane; inspect area, timing, congestion and layout.

Verilator is for lint/simulation/assertions; UVM compatibility depends on installed Verilator and library version. OpenLane receives synthesizable RTL only, never testbench/UVM sources. The initial 20 ns clock is an exploratory digital constraint, not a UCIe PHY lane-rate claim.
