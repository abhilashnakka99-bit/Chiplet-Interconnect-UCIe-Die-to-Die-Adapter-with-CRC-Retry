// 16-lane byte remapper.
// lane_map_i[dst*4 +: 4] selects the source byte lane for destination lane dst.
// The map is valid iff all 16 source indices are selected (16 destinations,
// 16 possible source indices), which is equivalent to a permutation.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output wire  [127:0] data_o,
    output wire          map_valid_o
);
    function automatic logic [15:0] decode_onehot(input logic [3:0] selector);
        begin
            case (selector)
                4'd0:  decode_onehot=16'h0001;
                4'd1:  decode_onehot=16'h0002;
                4'd2:  decode_onehot=16'h0004;
                4'd3:  decode_onehot=16'h0008;
                4'd4:  decode_onehot=16'h0010;
                4'd5:  decode_onehot=16'h0020;
                4'd6:  decode_onehot=16'h0040;
                4'd7:  decode_onehot=16'h0080;
                4'd8:  decode_onehot=16'h0100;
                4'd9:  decode_onehot=16'h0200;
                4'd10: decode_onehot=16'h0400;
                4'd11: decode_onehot=16'h0800;
                4'd12: decode_onehot=16'h1000;
                4'd13: decode_onehot=16'h2000;
                4'd14: decode_onehot=16'h4000;
                4'd15: decode_onehot=16'h8000;
                default: decode_onehot=16'h0000;
            endcase
        end
    endfunction

    wire [15:0] lane_sel_oh [0:15];
    wire [15:0] coverage_mask;

    generate
        for (genvar lane = 0; lane < 16; lane++) begin : g_decode
            assign lane_sel_oh[lane] = decode_onehot(lane_map_i[lane*4 +: 4]);
        end
    endgenerate

    // Since there are exactly 16 selectors and a 16-element destination set,
    // complete coverage means no selector can be duplicated.
    assign coverage_mask = lane_sel_oh[0]  | lane_sel_oh[1]  |
                           lane_sel_oh[2]  | lane_sel_oh[3]  |
                           lane_sel_oh[4]  | lane_sel_oh[5]  |
                           lane_sel_oh[6]  | lane_sel_oh[7]  |
                           lane_sel_oh[8]  | lane_sel_oh[9]  |
                           lane_sel_oh[10] | lane_sel_oh[11] |
                           lane_sel_oh[12] | lane_sel_oh[13] |
                           lane_sel_oh[14] | lane_sel_oh[15];
    assign map_valid_o = (coverage_mask == 16'hffff);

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
