// Generic 16-lane byte permutation primitive; not UCIe lane-repair negotiation.
// lane_map_i packs one 4-bit source-lane index for each destination lane.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output logic [127:0] data_o,
    output logic         map_valid_o
);
    always_comb begin : p_lane_remap
        integer dst;
        logic [3:0] src;
        logic [15:0] seen;
        data_o = '0;
        seen = '0;
        map_valid_o = 1'b1;
        for (dst = 0; dst < 16; dst = dst + 1) begin
            src = lane_map_i[dst*4 +: 4];
            data_o[dst*8 +: 8] = data_i[src*8 +: 8];
            if (seen[src])
                map_valid_o = 1'b0;
            seen[src] = 1'b1;
        end
    end
endmodule
