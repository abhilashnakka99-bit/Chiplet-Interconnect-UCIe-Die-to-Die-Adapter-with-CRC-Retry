// Generic 16-lane byte permutation primitive; not UCIe lane-repair negotiation.
// lane_map_i packs one 4-bit source-lane index for each destination lane.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output logic [127:0] data_o,
    output logic         map_valid_o
);
    logic [15:0] seen;
    logic [15:0] lane_mask;
    integer dst;

    // Use a variable shift for byte selection; byte 0 occupies data_i[7:0].
    always_comb begin
        data_o = '0;
        for (dst = 0; dst < 16; dst = dst + 1) begin
            data_o[dst*8 +: 8] =
                (data_i >> (8 * lane_map_i[dst*4 +: 4])) & 128'hFF;
        end
    end

    // A valid remap is a permutation: each source lane appears exactly once.
    always_comb begin
        seen = '0;
        lane_mask = '0;
        map_valid_o = 1'b1;
        for (dst = 0; dst < 16; dst = dst + 1) begin
            lane_mask = 16'h0001 << lane_map_i[dst*4 +: 4];
            if ((seen & lane_mask) != 16'h0000)
                map_valid_o = 1'b0;
            seen = seen | lane_mask;
        end
    end
endmodule
