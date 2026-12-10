// =============================================================================
// ucie_crc16.sv
// -----------------------------------------------------------------------------
// Purely combinational CRC-16 over the 528-bit (header + payload) part of a
// 68B flit. Used twice in each adapter:
//   * TX side: generate the CRC that is appended to the outgoing flit.
//   * RX side: recompute the CRC and compare with the received one.
//
// BEGINNER NOTE:
//   The function in ucie_pkg describes the CRC one bit at a time (easy to
//   read). Because it is a fixed-length loop, synthesis "unrolls" it into a
//   tree of XOR gates, so the whole CRC is computed in one clock cycle.
// =============================================================================
module ucie_crc16
(
  input  logic [ucie_pkg::CRC_DATA_W-1:0] data_i,
  output logic [ucie_pkg::CRC_W-1:0]      crc_o
);
  assign crc_o = ucie_pkg::crc16_calc(data_i);
endmodule
