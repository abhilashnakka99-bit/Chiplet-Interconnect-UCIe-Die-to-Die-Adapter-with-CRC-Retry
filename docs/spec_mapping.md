# UCIe 1.1 specification mapping

Reference: *Universal Chiplet Interconnect Express (UCIe) Specification, Revision 1.1, Version 1.0, July 10, 2023.*

| RTL area | Specification mapping | Implemented behavior / limit |
|---|---|---|
| Streaming Format 2 | Chapter 3, Flit formats | 68B flit with 2B header, 64B protocol data and 2B mainband CRC. |
| Sequence number | Chapter 3, retry-enabled flit header | Internal 8-bit allocator reserves zero and wraps 255 to 1. |
| PDS | Chapter 3, PDS description and Format 2 header | Explicit two-byte PDS marker; byte alignment to 64B; at least 128 zero bytes; extra 64B zero chunks to finish on a 256B transfer boundary. Receiver detects PDS and suppresses marker/fill. Implicit PDS fill is initiated on retry/retrain. |
| Consecutive flit alignment | Chapter 3, Streaming Protocol transfer rules | Byte serializer emits adjacent 68B flits with no bubble. 68B modulo 64B gives a four-byte phase advance; the byte serializer naturally carries this phase across transfers. No full multi-lane gearbox is claimed. |
| Mainband CRC | Section 3.7 and CRC polynomial/bit-order definition | 16-bit mainband CRC-16 generator/checker for the selected message format. Direct golden crc_gen.vs comparison remains pending. |
| Retry | Section 3.8, retry scheduling | Cumulative ACK, NAK go-back-N, 9-bit saturating timeout counter, 375-Flit-Time threshold, 128-flit sequence-handshake retrain counter, NOP insertion during handshake. flit_time_tick_i is supplied externally. |
| Sideband packet | Chapter 6, sideband packet format | 64-bit header over two 32-bit phases, optional 64-bit data over two more phases; opcode determines data presence/width; CP/DP parity checked. The specification does not define a sideband CRC. |
| Sideband local credits | FDI/RDI sideband flow-control sections | Independent local credit counter, bounded 0..32, one credit per credited packet; completion opcodes bypass request/message credits. The packet Cr field is distinct and is not substituted for local credit return. |
| FDI/RDI state | Chapter 8, FDI/RDI interface and state definitions | Single-stack request/status bridge for the selected common states, adapter-parameter-ready gating, linkerror propagation and retry-driven retrain. Full LSM timing/negotiation not modeled. |
| PHY/lane control | PHY and lane-repair chapters | Digital behavioral PHY and generic 16-lane permutation only; not electrical training, deskew, repair negotiation or lane-rate implementation. |

This table is a traceability aid, not a certification statement. Check the exact specification revision and applicable errata before making conformance claims.
