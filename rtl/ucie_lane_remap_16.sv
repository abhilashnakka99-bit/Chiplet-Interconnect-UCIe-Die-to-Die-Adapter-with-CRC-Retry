// 16-lane byte remapper.
// lane_map_i[dst*4 +: 4] selects the source byte lane for destination lane dst.
// A legal map is a permutation of all 16 source lanes.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output wire  [127:0] data_o,
    output wire          map_valid_o
);
    wire [15:0] lane_sel_oh [0:15];
    wire [15:0] coverage_mask;

    // Decode each four-bit selector to a one-hot source mask.
    // The shift expression is sized to 16 bits and avoids simulator-specific
    // function argument behaviour on variable part-select expressions.
    generate
        for (genvar lane = 0; lane < 16; lane++) begin : g_decode
            assign lane_sel_oh[lane] =
                (16'h0001 << lane_map_i[lane*4 +: 4]);
        end
    endgenerate

    // With 16 selectors and 16 possible source lanes, complete coverage
    // proves that every source is selected exactly once.
    assign coverage_mask = lane_sel_oh[0]  | lane_sel_oh[1]  |
                           lane_sel_oh[2]  | lane_sel_oh[3]  |
                           lane_sel_oh[4]  | lane_sel_oh[5]  |
                           lane_sel_oh[6]  | lane_sel_oh[7]  |
                           lane_sel_oh[8]  | lane_sel_oh[9]  |
                           lane_sel_oh[10] | lane_sel_oh[11] |
                           lane_sel_oh[12] | lane_sel_oh[13] |
                           lane_sel_oh[14] | lane_sel_oh[15];
    assign map_valid_o = (coverage_mask == 16'hffff);

    // Statically decoded 16:1 byte mux for each destination lane.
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
