# Project scope and completion criteria

## Target

A SystemVerilog research implementation of a **selected UCIe 1.1, single-stack Streaming Protocol, Format 2, retry-enabled adapter datapath**. It models 68-byte flits (2-byte header, 64-byte protocol data, 2-byte mainband CRC) and the connected FDI/RDI digital interfaces.

This is not UCIe-certified IP and must not be presented as complete standards compliance. The implementation is intentionally bounded to a documented, testable adapter subset.

## Implemented RTL in this branch

- Format 2 DATA/NOP header generation, sequence field management and non-zero sequence allocator (255 wraps to 1).
- 68-byte flit formatting, mainband CRC-16 generation/checking, and RX payload gating.
- Continuous byte-stream RDI serializer with active/prefetch buffering, no inter-flit gaps, byte-phase tracking, explicit PDS insertion, and implicit PDS fill on retry/retrain.
- RDI stream receiver with 68-byte reassembly, explicit PDS any-two-of-four detection for retry-enabled links, implicit PDS handling, zero-fill validation, and suppression of PDS/fill/Adapter NOP traffic before the Protocol Layer path.
- Bounded replay storage with cumulative ACK retirement, NAK go-back-N replay, backpressure-safe control acceptance, oldest-unacknowledged sequence tracking, and a directed wrap test.
- Replay-timeout watchdog with 9-bit saturating count, configurable Flit Time pulse input, default 375-Flit-Time replay threshold, sticky timeout replay request, and 128-Flit sequence-handshake retrain threshold. NOP Flits are inserted while sequence handshake is active and no payload is present.
- Sideband opcode decode for selected register-access, message and completion encodings; two 32-bit header phases and optional data phases; CP/DP parity generation/checking; 32-bit data zero-padding; and an independent local credit loop. Completions bypass the local request/message credit pool.
- Single-stack FDI/RDI state bridge for Reset, Active, Active.PMNAK, L1, L2, LinkReset, LinkError, Retrain and Disabled status encodings, adapter parameter-ready gating, link-error propagation and retry-driven retrain request.
- Integrated FDI-to-RDI TX and RDI-to-FDI RX path with internally allocated sequence numbers, CRC validation and PDS handling.
- Directed SystemVerilog tests for flit CRC, replay, lane remapping, PDS stream insertion, timeout/wrap, sideband phases/parity/credits, and FDI/RDI loopback.
- Class-based UVM source environment with mainband and sideband agents, randomized sequences, monitors, expected/observed scoreboards, and functional coverage groups.

## Protocol clarification: sideband integrity

UCIe sideband uses **Control Parity (CP)** and **Data Parity (DP)** fields. It does not define a sideband CRC field. The sideband implementation therefore generates and checks CP/DP rather than inventing a CRC mechanism. Sideband credits are a separate local FDI/RDI flow-control mechanism; the packet-header Cr bit is not used as a substitute for local credit return.

## Deliberate limits

- The byte-stream datapath is a single-stack digital model. A full multi-lane RDI datapath, lane-width gearbox, lane deskew, repair negotiation, retimer behavior, and electrical PHY are not implemented.
- Replay timing is driven by a system-provided flit_time_tick_i; the module does not derive Flit Time from negotiated PHY width/rate. The replay FIFO and NAK scheduler are bounded and do not model every retry substate, all protocol error recovery, or every UCIe scheduler corner case.
- Sideband phase transfer and local credits are implemented for the listed opcodes. Full sideband arbitration, complete parameter-exchange state machine, all LinkMgmt messages, end-to-end Cr credit accounting, and every mandatory receiver-buffer guarantee are outside this implementation.
- FDI/RDI integration covers the selected single-stack Streaming path and common link states. It does not reproduce every timing rule, all stacks/protocols, full Adapter LSM sequencing, or all parameter negotiation.
- The UVM environment is source-complete for the selected mainband and sideband paths, but simulator compilation and coverage closure must be reported only after running it with a supported IEEE 1800.2 UVM simulator.
- The mainband CRC has a Python bit-serial reference model and RTL-vs-model tests. Direct comparison with the official specification crc_gen.vs attachment remains a separate verification gate.
- The behavioral PHY remains a digital fault injector, not an electrical/high-speed PHY model.

## Validation gates

1. Verilator lint exits successfully with no unexplained warnings.
2. Every directed Python and SystemVerilog regression passes locally and in GitHub Actions.
3. Mainband CRC RTL is compared to the official specification reference attachment and reproducible vectors are checked in.
4. The adapter-level UVM environment compiles and executes on an IEEE UVM-capable simulator; scoreboard errors are zero and functional coverage is reviewed.
5. OpenLane synthesis/PPA/DRC/LVS are intentionally not run as part of this task, as requested.

## Naming rule

Use **“UCIe 1.1-inspired selected adapter subset”** or **“UCIe 1.1 Format 2 adapter research implementation.”** Do not claim fully UCIe compliant, certified, verified IP or silicon/PHY interoperability.
