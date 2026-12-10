// =============================================================================
// ucie_pkg.sv
// -----------------------------------------------------------------------------
// Shared constants, encodings and helper functions for the UCIe-style
// Die-to-Die (D2D) Adapter.
//
// BEGINNER NOTE:
//   A SystemVerilog "package" is a container for things many files need to
//   agree on (bus widths, state encodings, message codes...). Every RTL and
//   testbench file refers to these as ucie_pkg::NAME (RTL) or imports them
//   with `import ucie_pkg::*;` (testbench), so a width changed here changes
//   everywhere.
//
// SPEC NOTE:
//   This design is *inspired by* UCIe 1.x (68B Flit Format, Retry, Link
//   state machine, sideband). Field positions, message codes and the exact
//   training sequence are simplified and are NOT bit-accurate to the spec.
//   The README lists every simplification.
// =============================================================================
package ucie_pkg;

  // ---------------------------------------------------------------------------
  // 68-Byte flit layout   (UCIe "68B Flit Format": 2B hdr + 64B data + 2B CRC)
  //
  //   bit  543 ........ 528 | 527 ................... 16 | 15 ....... 0
  //        [   CRC-16     ] | [  64-byte payload      ]  | [ header  ]
  //
  // CRC covers header + payload (bits 527:0).
  // ---------------------------------------------------------------------------
  localparam int FLIT_BYTES = 68;
  localparam int FLIT_W     = FLIT_BYTES * 8;  // 544
  localparam int HDR_W      = 16;
  localparam int PAYLOAD_W  = 512;             // 64 bytes
  localparam int CRC_W      = 16;
  localparam int CRC_DATA_W = HDR_W + PAYLOAD_W; // 528 bits protected by CRC

  // Protocol-layer (FDI-like) interface: 32-byte beats, 2 beats per flit
  localparam int FDI_W      = 256;

  // ---------------------------------------------------------------------------
  // Flit header (16 bits)
  //   [15:14] flit type     : NOP or DATA
  //   [13:12] ack command   : piggy-backed ACK / NAK for the *other* direction
  //   [11:6]  sequence num  : seq of this DATA flit
  //   [5:0]   ack seq       : seq the ACK/NAK refers to
  // ---------------------------------------------------------------------------
  localparam int SEQ_W = 6;               // 64 sequence numbers
  localparam logic [1:0] FT_NOP  = 2'd0;
  localparam logic [1:0] FT_DATA = 2'd1;

  localparam logic [1:0] AC_NONE = 2'd0;
  localparam logic [1:0] AC_ACK  = 2'd1;  // "I received everything up to ack_seq"
  localparam logic [1:0] AC_NAK  = 2'd2;  // "Please replay starting at ack_seq"

  // ---------------------------------------------------------------------------
  // CRC-16. Polynomial 0x1F053 (x^16+x^15+x^14+x^13+x^12+x^6+x^4+x+1), the
  // CRC used by CXL/UCIe 68B flits (verify against the spec revision you
  // cite). The implicit x^16 term is dropped => 16'hF053.
  // Processed MSB-first, initial value 0xFFFF, no final XOR.
  // ---------------------------------------------------------------------------
  localparam logic [15:0] CRC_POLY = 16'hF053;
  localparam logic [15:0] CRC_INIT = 16'hFFFF;

  // ---------------------------------------------------------------------------
  // Lanes. 16 logical data lanes + 2 spare (redundant) physical lanes.
  // One flit = 544 bits = 16 lanes x 34 bits ("34 UI per flit on x16").
  // ---------------------------------------------------------------------------
  localparam int N_LANES   = 16;
  localparam int N_SPARE   = 2;
  localparam int N_PHY     = N_LANES + N_SPARE;   // 18 physical lanes
  localparam int LANE_W    = FLIT_W / N_LANES;    // 34 bits per lane per flit
  localparam int PHY_W     = N_PHY * LANE_W;      // 612-bit physical bus

  // ---------------------------------------------------------------------------
  // Link (adapter) state machine encoding
  // ---------------------------------------------------------------------------
  localparam logic [3:0] LS_RESET      = 4'd0;
  localparam logic [3:0] LS_SBINIT     = 4'd1;  // sideband up + parameter exchange
  localparam logic [3:0] LS_LANE_TRAIN = 4'd2;  // mainband pattern + lane repair
  localparam logic [3:0] LS_LINKINIT   = 4'd3;  // final "go active" handshake
  localparam logic [3:0] LS_ACTIVE     = 4'd4;
  localparam logic [3:0] LS_RETRAIN    = 4'd5;  // asking partner to retrain
  localparam logic [3:0] LS_PM_DRAIN   = 4'd6;  // emptying retry buffer before PM
  localparam logic [3:0] LS_PM_WAIT    = 4'd7;  // waiting for partner PM ack
  localparam logic [3:0] LS_L1         = 4'd8;
  localparam logic [3:0] LS_L2         = 4'd9;
  localparam logic [3:0] LS_LINKERROR  = 4'd10;

  // Power-management request encoding (protocol layer -> adapter)
  localparam logic [1:0] PM_NONE = 2'd0;
  localparam logic [1:0] PM_L1   = 2'd1;
  localparam logic [1:0] PM_L2   = 2'd2;

  // ---------------------------------------------------------------------------
  // Sideband message (64 bits)
  //   [7:0]   opcode
  //   [55:8]  data (48 bits)
  //   [62:56] reserved (0)
  //   [63]    even parity over bits [62:0]
  // Serial framing on the 1-bit sideband wire: 1 start bit (1), 64 data bits
  // LSB first, then at least 1 idle bit (0).
  // ---------------------------------------------------------------------------
  localparam int SB_MSG_W = 64;
  localparam logic [7:0] SB_PARAM_REQ   = 8'h01;
  localparam logic [7:0] SB_PARAM_RSP   = 8'h02;
  localparam logic [7:0] SB_MASK_REQ    = 8'h03;
  localparam logic [7:0] SB_MASK_RSP    = 8'h04;
  localparam logic [7:0] SB_ACTIVE_REQ  = 8'h05;
  localparam logic [7:0] SB_ACTIVE_RSP  = 8'h06;
  localparam logic [7:0] SB_RETRAIN_REQ = 8'h07;
  localparam logic [7:0] SB_RETRAIN_RSP = 8'h08;
  localparam logic [7:0] SB_PM_REQ      = 8'h09;
  localparam logic [7:0] SB_PM_RSP      = 8'h0A;

  // Capability bits exchanged in PARAM_REQ/RSP
  localparam int CAP_68B   = 0;
  localparam int CAP_256B  = 1;
  localparam int CAP_RETRY = 2;

  // ---------------------------------------------------------------------------
  // Helper functions
  // ---------------------------------------------------------------------------

  // Bit-serial CRC unrolled into a parallel XOR tree by synthesis.
  function automatic logic [15:0] crc16_calc(input logic [CRC_DATA_W-1:0] d);
    logic [15:0] c;
    logic        fb;
    c = CRC_INIT;
    for (int i = CRC_DATA_W-1; i >= 0; i = i - 1) begin
      fb = c[15] ^ d[i];
      c  = {c[14:0], 1'b0};
      if (fb) c = c ^ CRC_POLY;
    end
    crc16_calc = c;
  endfunction

  // Build a sideband message with parity filled in.
  function automatic logic [63:0] sb_msg(input logic [7:0] op, input logic [47:0] data);
    logic [63:0] m;
    m = {1'b0, 7'd0, data, op};
    m[63] = ^m[62:0];
    sb_msg = m;
  endfunction

  // Count ones in an N_PHY-wide lane mask.
  function automatic logic [4:0] popcnt_lanes(input logic [N_PHY-1:0] m);
    logic [4:0] n;
    n = '0;
    for (int i = 0; i < N_PHY; i = i + 1) n = n + {4'd0, m[i]};
    popcnt_lanes = n;
  endfunction

  // Lane-training pattern for physical lane p. 34 bits; never all-0/all-1,
  // and its inverse is sent on alternate cycles so a stuck lane always fails.
  function automatic logic [LANE_W-1:0] lane_pattern(input logic [4:0] p);
    logic [4:0] id;
    id = p;
    lane_pattern = {2'b10, id, ~id, 22'h2A_5C3A ^ {17'd0, id}};
  endfunction

endpackage
