# Architecture and data mapping

## 1. Regular Format 2 flit path

The selected regular Streaming Protocol Format 2 representation is 68 bytes:

1. Header Byte 0
2. Header Byte 1
3. 64 bytes of Protocol Layer data
4. CRC Byte 0
5. CRC Byte 1

The RTL presents these bytes as a 544-bit logical vector. It does not model RDI transfer beats, PHY lane striping, electrical encoding, or lane deskew.

## 2. Retry-enabled header fields

`ucie_flit_header_encoder` creates a 16-bit header with Byte 0 in bits `[7:0]` and Byte 1 in bits `[15:8]`.

### Header Byte 0

| Bits | Streaming Protocol meaning |
|---|---|
| `[7:6]` | `00`: D2D Adapter NOP; `01`: Protocol Layer Flit; other encodings reserved |
| `[5]` | Stack ID |
| `[4]` | PDS indicator for the special PDS header; zero for regular flits |
| `[3:0]` | Upper nibble of sequence field `S[7:4]` |

### Header Byte 1

| Bits | Meaning |
|---|---|
| `[7:6]` | `00`: regular header; `11`: PDS header; other encodings reserved |
| `[5:4]` | `00`: explicit sequence; `01`: ACK; `10`: NAK; `11`: reserved |
| `[3:0]` | Lower nibble of sequence field `S[3:0]` |

Sequence value zero is reserved. For ACK, `S` is the acknowledged sequence. For NAK, the wire field carries 255 when the requested sequence `N` is 1; otherwise it carries `N-1`. The encoder accepts the requested sequence `N`; the decoder normalizes the wire value back to `N` for the replay controller.

## 3. CRC mapping

`ucie_crc16_gen` consumes 528 input bits representing 66 bytes (header plus payload). The implementation applies the UCIe 1.1 polynomial `x^16 + x^15 + x^2 + 1`, initial value `16'h0000`, and LSB-first bit processing within each byte. The 66 transmitted message bytes are followed by 62 zero bytes in the 128-byte CRC calculation. CRC output `[7:0]` maps to CRC Byte 0; `[15:8]` maps to CRC Byte 1.

The generator uses a generated parallel XOR matrix. `tests/ucie_crc_reference.py` is a separate bit-serial model used to cross-check the generated equations. The official specification says its attached `crc_gen.vs` must be used as the golden reference; that attachment still needs a direct comparison before calling this implementation golden-verified.

## 4. Formatter and RX path

`ucie_flit_formatter` is a one-entry elastic buffer. It captures header, payload, and computed CRC atomically when `valid_i && ready_o`. It supports backpressure and simultaneous consumption/refill. The RX checker recomputes CRC, forwards only good payloads, and pulses a CRC error for a consumed bad flit.

## 5. Retry buffer

`ucie_tx_replay_buffer` is a bounded circular store for complete logical flits. It tracks allocated, sent, and outstanding entries; performs cumulative ACK removal; and implements a go-back-N replay from the NAK-requested sequence through the currently sent tail. It is a teaching subset, not a complete implementation of all UCIe retry scheduling, timer, sequencing, and flow-control requirements. Sequence wrap and boundary conditions require further randomized/scoreboard testing before treating the buffer as production-ready.

## 6. PDS path

PDS is not represented as a normal 68-byte payload flit. `ucie_pds_controller` emits the special two-byte PDS header and calculates pad-to-64-byte and subsequent zero-64-byte-chunk counts. It does not serialize the variable-length PDS marker/padding into a continuous byte stream. A future integration block must consume these controls and insert the marker at the proper flit-stream boundary.

## 7. Abstract control and modeling blocks

- `ucie_link_fsm`: models top-level progression through RESET, SBINIT, MBINIT, MBTRAIN, LINKINIT, ACTIVE, L1, L2, PHYRETRAIN, and TRAINERROR. It abstracts detailed training substates and negotiated parameters.
- `ucie_sideband_channel`: one-entry bidirectional ready/valid packet transport; no sideband flit framing, CRC, arbitration, credit, or electrical signaling.
- `ucie_behavioral_phy`: digital elastic channel with deterministic bit-mask corruption and packet drop injection; no analog/electrical/BER/timing model.
- `ucie_lane_remap_16`: generic 16-lane byte permutation with duplicate-map detection; not the UCIe repair negotiation/protocol.

## 8. Physical design boundary

OpenLane receives only the synthesizable TX adapter slice and its dependencies. Verification classes, testbench modules, Python scripts, and behavioral-only PHY are excluded. Sky130A implementation results describe this low-speed educational digital logic only, not a UCIe PHY.
