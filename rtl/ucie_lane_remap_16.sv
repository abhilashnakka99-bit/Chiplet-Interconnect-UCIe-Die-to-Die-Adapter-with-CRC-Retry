// 16-lane byte remapper.
// lane_map_i[dst*4 +: 4] selects the source byte lane for destination lane dst.
// A legal map is a permutation of source lanes 0..15.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output logic [127:0] data_o,
    output logic         map_valid_o
);
    logic [3:0] src_sel;

    always_comb begin
        data_o      = '0;
        map_valid_o = 1'b1;
        src_sel     = '0;

        for (int dst = 0; dst < 16; dst++) begin
            src_sel = lane_map_i[dst*4 +: 4];

            // A map is legal only when every destination selects a unique source.
            for (int other = 0; other < 16; other++) begin
                if ((other != dst) &&
                    (lane_map_i[dst*4 +: 4] == lane_map_i[other*4 +: 4]))
                    map_valid_o = 1'b0;
            end

            // Explicit decode keeps the four-bit selector unsigned and bounded.
            case (src_sel)
                4'd0:  data_o[dst*8 +: 8] = data_i[0*8 +: 8];
                4'd1:  data_o[dst*8 +: 8] = data_i[1*8 +: 8];
                4'd2:  data_o[dst*8 +: 8] = data_i[2*8 +: 8];
                4'd3:  data_o[dst*8 +: 8] = data_i[3*8 +: 8];
                4'd4:  data_o[dst*8 +: 8] = data_i[4*8 +: 8];
                4'd5:  data_o[dst*8 +: 8] = data_i[5*8 +: 8];
                4'd6:  data_o[dst*8 +: 8] = data_i[6*8 +: 8];
                4'd7:  data_o[dst*8 +: 8] = data_i[7*8 +: 8];
                4'd8:  data_o[dst*8 +: 8] = data_i[8*8 +: 8];
                4'd9:  data_o[dst*8 +: 8] = data_i[9*8 +: 8];
                4'd10: data_o[dst*8 +: 8] = data_i[10*8 +: 8];
                4'd11: data_o[dst*8 +: 8] = data_i[11*8 +: 8];
                4'd12: data_o[dst*8 +: 8] = data_i[12*8 +: 8];
                4'd13: data_o[dst*8 +: 8] = data_i[13*8 +: 8];
                4'd14: data_o[dst*8 +: 8] = data_i[14*8 +: 8];
                4'd15: data_o[dst*8 +: 8] = data_i[15*8 +: 8];
                default: begin
                    data_o[dst*8 +: 8] = '0;
                    map_valid_o = 1'b0;
                end
            endcase
        end

        if (!map_valid_o)
            data_o = '0;
    end
endmodule
