// 16-lane byte remapper.
// lane_map_i[dst*4 +: 4] selects the source byte lane for destination lane dst.
// A legal map is a permutation: every source lane is selected exactly once.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output wire  [127:0] data_o,
    output wire          map_valid_o
);
    wire [255:0] duplicate_pairs;

    // Static, fully elaborated pairwise comparison avoids variable-index
    // semantics in the uniqueness check and synthesizes as simple compare logic.
    generate
        for (genvar d = 0; d < 16; d++) begin : g_duplicate_dst
            for (genvar s = 0; s < 16; s++) begin : g_duplicate_src
                if (d == s) begin : g_same
                    assign duplicate_pairs[d*16+s] = 1'b0;
                end else begin : g_compare
                    assign duplicate_pairs[d*16+s] =
                        (lane_map_i[d*4 +: 4] == lane_map_i[s*4 +: 4]);
                end
            end
        end
    endgenerate

    assign map_valid_o = ~(|duplicate_pairs);

    // Static one-of-16 mux for each destination byte lane.
    generate
        for (genvar dst = 0; dst < 16; dst++) begin : g_lane_mux
            wire [3:0] src;
            logic [7:0] selected_data;
            assign src = lane_map_i[dst*4 +: 4];

            always_comb begin
                selected_data = 8'h00;
                case (src)
                    4'd0:  selected_data = data_i[0*8 +: 8];
                    4'd1:  selected_data = data_i[1*8 +: 8];
                    4'd2:  selected_data = data_i[2*8 +: 8];
                    4'd3:  selected_data = data_i[3*8 +: 8];
                    4'd4:  selected_data = data_i[4*8 +: 8];
                    4'd5:  selected_data = data_i[5*8 +: 8];
                    4'd6:  selected_data = data_i[6*8 +: 8];
                    4'd7:  selected_data = data_i[7*8 +: 8];
                    4'd8:  selected_data = data_i[8*8 +: 8];
                    4'd9:  selected_data = data_i[9*8 +: 8];
                    4'd10: selected_data = data_i[10*8 +: 8];
                    4'd11: selected_data = data_i[11*8 +: 8];
                    4'd12: selected_data = data_i[12*8 +: 8];
                    4'd13: selected_data = data_i[13*8 +: 8];
                    4'd14: selected_data = data_i[14*8 +: 8];
                    4'd15: selected_data = data_i[15*8 +: 8];
                    default: selected_data = 8'h00;
                endcase
            end

            assign data_o[dst*8 +: 8] = map_valid_o ? selected_data : 8'h00;
        end
    endgenerate
endmodule
