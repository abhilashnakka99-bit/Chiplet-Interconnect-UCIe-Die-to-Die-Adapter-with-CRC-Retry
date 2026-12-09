# UCIe 1.1 specification mapping

Reference: *Universal Chiplet Interconnect Express (UCIe) Specification, Revision 1.1, Version 1.0, July 10, 2023*.

| RTL area | Specification reference | Project mapping / limitation |
|---|---|---|
| 68B Streaming Format 2 | Chapter 3, Flit formats; Table 3-3 | Regular header + 64B protocol data + 2B CRC. Only the selected Streaming Protocol subset is represented. |
| Retry-enabled header | Table 3-3, Format 2 with Retry | Encodes Streaming Protocol ID, stack ID, PDS bit, header type, ACK/NAK and sequence field. Reserved encodings are not emitted by the supported encoder modes. |
| NAK wire sequence | Table 3-3 | `S=255` for requested `N=1`, otherwise `S=N-1`; decoder converts to requested `N`. |
| PDS marker | Chapter 3, PDS description and Table 3-3 | Separate special two-byte marker; zero-padding counts are calculated, but no stream insertion logic is implemented. |
| CRC | Section 3.7 and Figure 3-27 | 16-bit polynomial `x^16+x^15+x^2+1`, init 0, 128B message, bit 0 through bit 7 per byte, zero extension. Direct `crc_gen.vs` golden attachment comparison remains pending. |
| Retry | Section 3.8 | Bounded cumulative ACK + go-back-N teaching model; not a complete scheduler or full retry state machine. |
| Link initialization/training | Chapter 4, especially training and link state flows | High-level state labels only; detailed state submachines and electrical behavior are abstracted. |
| Sideband | Chapter 6, especially sideband architecture and packet transport | Abstract ready/valid packet channel only; no protocol-complete sideband implementation. |

Official spec copy consulted: [UCIe Specification Revision 1.1 PDF](https://tmng-al.uspto.gov/resting2/api/casedoc/cms/case/99231699/tmdocument/20250612064611159321SPE0011.pdf).

This table is a traceability aid, not a certification statement. Always check the exact revision and any errata before claiming conformance.
