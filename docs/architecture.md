# Initial RTL architecture
## ucie_flit_formatter
One-entry elastic buffer building a logical 68-byte flit from a 64-byte payload, adapter metadata and external CRC. CRC and RDI byte/lane alignment are separate functions.

| Field | Output bits | Source |
|---|---:|---|
| Header byte 0 | [7:0] | {protocol_id, stack_id, pds, seq_num[7:4]} |
| Header byte 1 | [15:8] | header type, ack_nak, seq_num[3:0] |
| Payload | [527:16] | payload_i; [7:0] is byte 0 |
| CRC | [543:528] | crc_i; low byte first |

Regular header type is encoded 00; PDS header type 11 in this initial mapping. Verify all field encodings/reserved values against the selected UCIe specification before claiming interoperability.

Ready/valid: ready_o = !valid_q || ready_i. Empty accepts input; full/stalled holds output stable; full/consumed can accept a replacement in the same cycle. Active-low asynchronous reset clears valid and data.

Not implemented here: CRC computation, replay/retry, sequence allocation, FDI/RDI handshakes, lane mapping, sideband or PHY training. A flat 544-bit bus is a logical flit, not physical serialization.
