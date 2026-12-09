# Verification plan

## Automated CI regression

The GitHub Actions workflow runs Python reference tests, Verilator lint and all directed SystemVerilog tests.

| Test | Primary checks |
|---|---|
| tb_flit_crc | Format-2 header, flit assembly, CRC generation/checking, RX CRC gate |
| tb_retry_buffer | FIFO ordering, NAK go-back-N, TX stall stability, cumulative ACK, oldest sequence and 255->1 wrap |
| tb_control_phy | Link-state transitions, PDS helper, abstract sideband channel, behavioral PHY injection, lane permutation/duplicate map, sequence allocator |
| tb_tx_adapter_top | DATA header, CRC, formatter, replay enqueue, ACK retirement |
| tb_pds_stream_tx | Two consecutive 68B flits without inter-flit gap, explicit PDS marker/padding/256B alignment, implicit PDS fill |
| tb_retry_timeout_ctrl | Sticky timeout replay request, oldest sequence, 128-flit handshake retrain threshold, sequence zero skip/wrap |
| tb_sideband_packet | Opcode classification, header/data phase order, CP/DP parity, 32-bit zero padding, completion credit bypass, local credit return |
| tb_fdi_rdi_adapter | FDI Active gating, internal sequence allocation, TX/RX stream loopback, mainband CRC, PDS not forwarded to FDI |

## UVM environment

The optional UVM source contains:
- Mainband agent: randomized 64B payloads, per-transaction sequence observation, ACK generation, periodic PDS insertion, and monitors.
- Sideband agent: randomized supported opcodes, 32/64-bit data phases, completion and credited packet traffic.
- Scoreboard: expected-vs-observed mainband payload and sideband header/data comparisons.
- Functional coverage: sequence ranges, stack ID, RDI byte phase, FDI/RDI status, sideband data presence/width and local-credit occupancy.

The UVM target requires UVM_HOME and a simulator with IEEE 1800.2 class support. It must be run and its scoreboard/coverage output reviewed before claiming UVM regression pass or coverage closure.

## Manual closure items

- Compare CRC RTL against the official crc_gen.vs attachment.
- Run the UVM regression on Questa/Xcelium/VCS or a compatible simulator.
- OpenLane PPA/DRC/LVS are excluded from this work as requested.
