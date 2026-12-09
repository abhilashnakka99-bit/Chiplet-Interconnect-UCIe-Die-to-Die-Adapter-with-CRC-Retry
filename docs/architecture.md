# Architecture

## Mainband transmit path

FDI 64B payload -> internal sequence allocator -> Format 2 header encoder -> CRC-16 -> elastic flit formatter -> cumulative-ACK replay FIFO -> byte-stream PDS serializer -> RDI byte interface.

The serializer has an active flit register plus a prefetch register. It transfers all 68 bytes of a flit contiguously and may prefetch the next flit while the active one is streaming. The modulo-256 stream position is tracked in bytes. An explicit PDS request drains buffered flits, writes the two-byte PDS marker, pads to the next 64-byte boundary, transfers at least 128 zero bytes, and extends zero fill to the next 256-byte boundary. The implicit PDS path omits the marker and performs the same alignment/fill after retry or retrain.

## Mainband receive path

RDI bytes -> PDS signature detector / byte-stream reassembler -> regular 68B flit -> mainband CRC checker -> FDI 64B payload.

Retry-enabled PDS detection uses the two-of-four signature. The receiver consumes explicit marker, padding and zero-fill bytes internally. Adapter NOP/idle flits are suppressed; only Protocol Layer DATA flits reach the FDI payload output.

## Retry controller

The replay queue stores complete 68B flits and their sequence numbers. Cumulative ACK removes all sent entries through the ACKed sequence. NAK is normalized to the requested first sequence and starts go-back-N replay from that entry. Sequence search is queue-order based, so the allocator can wrap 255 -> 1 without using sequence zero.

The timeout controller accepts one external Flit Time tick. It saturates its counter at 9'h1FF, requests replay of the oldest outstanding sequence after the configured threshold (default 375), and holds the request until replay storage accepts it. During sequence-number handshake it counts actual serialized flits, creates NOPs when no payload is presented, and requests retrain at the configured 128-flit threshold.

## Sideband path

The opcode decoder determines whether each packet has no data, 32-bit data or 64-bit data. The TX path serializes the 64-bit header in two 32-bit phases and optional data in two further phases. The CP/DP codec computes/checks sideband parity; 32-bit data is zero extended. A separate local credit controller charges register accesses and messages, but not completions. RX returns a local credit when a credited packet is accepted by the consuming endpoint.

Sideband has CP/DP parity in this specification; no sideband CRC is defined here. The header Cr bit remains distinct from local FDI/RDI credit return.

## FDI/RDI bridge

A single-stack bridge propagates RDI PHY status to FDI status, gates mainband TX/RX until Active and adapter parameter readiness, forwards PM/reset/retrain requests, and propagates LinkError on the dedicated linkerror signal. The wrapper owns the TX sequence allocator and integrates mainband TX, RDI byte serialization, RX PDS stripping and CRC checking.

## Verification

Directed tests cover flit CRC, replay and sequence wrap, stream continuity and PDS, retry timeout/handshake threshold, lane remapping, sideband opcode phases/parity/local credits, and integrated FDI/RDI loopback. The UVM source uses separate mainband and sideband agents, random sequences, monitors, scoreboards and coverage groups.
