// =============================================================================
// ucie_lane_remap.sv
// -----------------------------------------------------------------------------
// Lane repair by "shift-around" remapping.
//
// A flit is split into 16 LOGICAL lanes (34 bits each). The package has 18
// PHYSICAL lanes: 16 + 2 spares. If training finds a broken physical lane,
// the logical lanes are shifted onto the next good physical lanes:
//
//   bad mask: phys 5 bad
//   logical : 0 1 2 3 4 - 5 6 7 8 9 10 11 12 13 14 15  -
//   physical: 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17
//
// Because at most N_SPARE (=2) lanes are ever repaired, logical lane i can
// only end up on physical lane i, i+1 or i+2. So every lane needs just a
// small 3:1 multiplexer instead of a full 16:1 crossbar:
//
//   nbad_below[p] = number of bad physical lanes below p (0..2, saturating)
//   TX: physical p carries logical (p - nbad_below[p])   if p is good
//   RX: logical i comes from physical i+k  where k = nbad_below[i+k] and
//       physical i+k is good  (exactly one k in 0..2 matches)
//
// The TX side uses the mask the PARTNER measured (it describes our TX -> its
// RX wires); the RX side uses the mask WE measured. Both sides learn the
// same mask through the sideband, so the mapping always matches.
// (More than 2 bad lanes never reaches here: the LSM goes to LINKERROR.)
// =============================================================================

// ----------------------------------------------------------- TX: logical->phys
module ucie_lane_remap_tx
(
  input  logic [ucie_pkg::FLIT_W-1:0] flit_i,
  input  logic [ucie_pkg::N_PHY-1:0]  bad_mask_i,
  output logic [ucie_pkg::PHY_W-1:0]  phy_o
);
  logic [1:0] nbad_below [0:ucie_pkg::N_PHY-1];

  always_comb begin
    nbad_below[0] = 2'd0;
    for (int p = 1; p < ucie_pkg::N_PHY; p = p + 1)
      nbad_below[p] = (nbad_below[p-1] == 2'd2) ? 2'd2 : nbad_below[p-1] + {1'b0, bad_mask_i[p-1]};
  end

  always_comb begin
    phy_o = '0;
    for (int p = 0; p < ucie_pkg::N_PHY; p = p + 1) begin
      for (int k = 0; k <= ucie_pkg::N_SPARE; k = k + 1) begin
        // logical lane (p-k) must exist: 0 <= p-k < N_LANES
        if (p >= k && (p - k) < ucie_pkg::N_LANES) begin
          if (!bad_mask_i[p] && nbad_below[p] == 2'(k))
            phy_o[p*ucie_pkg::LANE_W +: ucie_pkg::LANE_W] = flit_i[(p-k)*ucie_pkg::LANE_W +: ucie_pkg::LANE_W];
        end
      end
    end
  end
endmodule

// ----------------------------------------------------------- RX: phys->logical
module ucie_lane_remap_rx
(
  input  logic [ucie_pkg::PHY_W-1:0]  phy_i,
  input  logic [ucie_pkg::N_PHY-1:0]  bad_mask_i,
  output logic [ucie_pkg::FLIT_W-1:0] flit_o
);
  logic [1:0] nbad_below [0:ucie_pkg::N_PHY-1];

  always_comb begin
    nbad_below[0] = 2'd0;
    for (int p = 1; p < ucie_pkg::N_PHY; p = p + 1)
      nbad_below[p] = (nbad_below[p-1] == 2'd2) ? 2'd2 : nbad_below[p-1] + {1'b0, bad_mask_i[p-1]};
  end

  always_comb begin
    flit_o = '0;
    for (int i = 0; i < ucie_pkg::N_LANES; i = i + 1) begin
      for (int k = 0; k <= ucie_pkg::N_SPARE; k = k + 1) begin
        if (!bad_mask_i[i+k] && nbad_below[i+k] == 2'(k))
          flit_o[i*ucie_pkg::LANE_W +: ucie_pkg::LANE_W] = phy_i[(i+k)*ucie_pkg::LANE_W +: ucie_pkg::LANE_W];
      end
    end
  end
endmodule
