// 16-lane byte remapper.
// lane_map_i[dst*4 +: 4] selects the source byte lane for destination lane dst.
// A legal map is a permutation: every source lane must be selected exactly once.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output logic [127:0] data_o,
    output logic         map_valid_o
);
    logic [15:0] used_lanes;
    integer unsigned src_index;

    always_comb begin
        used_lanes = '0;
        data_o     = '0;
        map_valid_o = 1'b1;

        for (int unsigned dst = 0; dst < 16; dst++) begin
            // A selector is exactly four bits, so it is always in [0, 15].
            // Keep it unsigned to avoid accidental sign extension for lanes 8-15.
            src_index = $unsigned(lane_map_i[dst*4 +: 4]);

            if (used_lanes[src_index]) begin
                map_valid_o = 1'b0;
            end else begin
                used_lanes[src_index] = 1'b1;
                data_o[dst*8 +: 8] = data_i[src_index*8 +: 8];
            end
        end

        // Do not expose a partial permutation when the map contains duplicates.
        if (!map_valid_o)
            data_o = '0;
    end
endmodule
