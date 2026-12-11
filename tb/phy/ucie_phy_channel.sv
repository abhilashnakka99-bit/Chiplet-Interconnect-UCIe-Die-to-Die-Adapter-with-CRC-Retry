// =============================================================================
// ucie_phy_channel.sv  --  Behavioral PHY + package channel model (TB only)
// -----------------------------------------------------------------------------
// Connects die A's adapter to die B's adapter:
//
//     A.phy_tx  --[ lane faults, bit errors, drops, latency ]-->  B.phy_rx
//     B.phy_tx  --[ lane faults, bit errors, drops, latency ]-->  A.phy_rx
//     A.sb_tx   --[ delay, optional frame corruption        ]-->  B.sb_rx
//     B.sb_tx   --[ delay, optional frame corruption        ]-->  A.sb_rx
//
// All impairments are controlled at run time through ucie_chan_if, which the
// UVM tests drive. This is NOT synthesizable (uses $urandom) -- it models the
// analog world the real PHY would live in.
// =============================================================================

// One direction of the channel
module ucie_phy_dir
  import ucie_pkg::*;
#(
  parameter int DIR    = 0,   // 0: A->B, 1: B->A
  parameter int SB_LAT = 4
)(
  input  logic             clk,
  input  logic             rst_n,
  input  logic             tx_valid,
  input  logic [PHY_W-1:0] tx_data,
  output logic             rx_valid,
  output logic [PHY_W-1:0] rx_data,
  input  logic             sb_in,
  output logic             sb_out,
  ucie_chan_if             cif
);
  localparam int MAXLAT = 32;

  logic             v_line [MAXLAT];
  logic [PHY_W-1:0] d_line [MAXLAT];

  int unsigned lat;
  always_comb begin
    lat = cif.latency;
    if (lat < 1)          lat = 1;
    if (lat > MAXLAT - 1) lat = MAXLAT - 1;
  end

  assign rx_valid = v_line[lat-1];
  assign rx_data  = d_line[lat-1];

  // ------------------------------------------------------------ mainband
  always @(posedge clk or negedge rst_n) begin : mainband
    logic             v;
    logic [PHY_W-1:0] d;
    int unsigned      nflip, bitpos;
    if (!rst_n) begin
      for (int i = 0; i < MAXLAT; i++) begin
        v_line[i] <= 1'b0;
        d_line[i] <= '0;
      end
    end else begin
      v = tx_valid;
      d = tx_data;

      // permanent lane faults (stuck-at-0), applied to every transfer
      for (int p = 0; p < N_PHY; p++)
        if (cif.stuck_mask[DIR][p]) d[p*LANE_W +: LANE_W] = '0;

      if (v) begin
        // flit drop: the receiver never sees this transfer
        // (drop_data looks at the header in physical lane 0, so it is only
        //  meant for tests without lane repair in this direction)
        if (cif.inject_drop[DIR] ||
            (cif.drop_data[DIR] && d[15:14] == FT_DATA) ||
            (cif.drop_ppm[DIR] != 0 && $urandom_range(999_999) < cif.drop_ppm[DIR])) begin
          v = 1'b0;
          cif.inject_drop[DIR] = 1'b0;
          if (d[15:14] == FT_DATA) cif.drop_data[DIR] = 1'b0;
          cif.n_drop[DIR]++;
        end
        // bit errors: flip 1..3 bits inside the 16 primary lanes
        else if (cif.inject_crc[DIR] ||
                 (cif.flit_err_ppm[DIR] != 0 &&
                  $urandom_range(999_999) < cif.flit_err_ppm[DIR])) begin
          nflip = $urandom_range(3, 1);
          for (int k = 0; k < nflip; k++) begin
            bitpos = $urandom_range(N_LANES*LANE_W - 1);
            d[bitpos] = ~d[bitpos];
          end
          cif.inject_crc[DIR] = 1'b0;
          cif.n_corrupt[DIR]++;
        end
      end

      v_line[0] <= v;
      d_line[0] <= d;
      for (int i = 1; i < MAXLAT; i++) begin
        v_line[i] <= v_line[i-1];
        d_line[i] <= d_line[i-1];
      end
    end
  end

  // ------------------------------------------------------------ sideband
  logic [SB_LAT-1:0] sb_dly;
  int                sb_bit;      // -1 = idle, else bit index inside frame
  assign sb_out = sb_dly[SB_LAT-1];

  always @(posedge clk or negedge rst_n) begin : sideband
    logic b;
    if (!rst_n) begin
      sb_dly <= '0;
      sb_bit = -1;
    end else begin
      b = sb_in;
      if (sb_bit < 0) begin
        if (b) sb_bit = 0;                       // start bit seen
      end else begin
        // corrupt data bit #20 of the frame (inside the 48-bit data field)
        if (sb_bit == 20 && cif.sb_corrupt[DIR]) begin
          b = ~b;
          cif.sb_corrupt[DIR] = 1'b0;
          cif.n_sb_corrupt[DIR]++;
        end
        sb_bit = (sb_bit == 63) ? -1 : sb_bit + 1;
      end
      sb_dly <= {sb_dly[SB_LAT-2:0], b};
    end
  end
endmodule

// Both directions
module ucie_phy_channel
  import ucie_pkg::*;
(
  input  logic             clk,
  input  logic             rst_n,
  // die A
  input  logic             a_tx_valid,
  input  logic [PHY_W-1:0] a_tx_data,
  output logic             a_rx_valid,
  output logic [PHY_W-1:0] a_rx_data,
  input  logic             a_sb_tx,
  output logic             a_sb_rx,
  // die B
  input  logic             b_tx_valid,
  input  logic [PHY_W-1:0] b_tx_data,
  output logic             b_rx_valid,
  output logic [PHY_W-1:0] b_rx_data,
  input  logic             b_sb_tx,
  output logic             b_sb_rx,
  ucie_chan_if             cif
);
  ucie_phy_dir #(.DIR(0)) u_ab (
    .clk, .rst_n, .tx_valid(a_tx_valid), .tx_data(a_tx_data),
    .rx_valid(b_rx_valid), .rx_data(b_rx_data),
    .sb_in(a_sb_tx), .sb_out(b_sb_rx), .cif);

  ucie_phy_dir #(.DIR(1)) u_ba (
    .clk, .rst_n, .tx_valid(b_tx_valid), .tx_data(b_tx_data),
    .rx_valid(a_rx_valid), .rx_data(a_rx_data),
    .sb_in(b_sb_tx), .sb_out(a_sb_rx), .cif);
endmodule
