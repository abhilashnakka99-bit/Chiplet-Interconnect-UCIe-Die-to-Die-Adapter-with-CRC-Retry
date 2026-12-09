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
        integer src_index;
        logic [15:0] seen;
        logic [15:0] src_mask;
        data_o = '0;
        seen = '0;
        src_mask = '0;
        map_valid_o = 1'b1;
        for (dst = 0; dst < 16; dst = dst + 1) begin
            src_index = int'(lane_map_i[dst*4 +: 4]);
            src_mask = 16'h0001 << src_index;
            if ((seen & src_mask) != 16'h0000)
                map_valid_o = 1'b0;
            seen = seen | src_mask;
            case (src_index)
                0:  data_o[dst*8 +: 8] = data_i[7:0];
                1:  data_o[dst*8 +: 8] = data_i[15:8];
                2:  data_o[dst*8 +: 8] = data_i[23:16];
                3:  data_o[dst*8 +: 8] = data_i[31:24];
                4:  data_o[dst*8 +: 8] = data_i[39:32];
                5:  data_o[dst*8 +: 8] = data_i[47:40];
                6:  data_o[dst*8 +: 8] = data_i[55:48];
                7:  data_o[dst*8 +: 8] = data_i[63:56];
                8:  data_o[dst*8 +: 8] = data_i[71:64];
                9:  data_o[dst*8 +: 8] = data_i[79:72];
                10: data_o[dst*8 +: 8] = data_i[87:80];
                11: data_o[dst*8 +: 8] = data_i[95:88];
                12: data_o[dst*8 +: 8] = data_i[103:96];
                13: data_o[dst*8 +: 8] = data_i[111:104];
                14: data_o[dst*8 +: 8] = data_i[119:112];
                15: data_o[dst*8 +: 8] = data_i[127:120];
                default: begin
                    data_o[dst*8 +: 8] = 8'h00;
                    map_valid_o = 1'b0;
                end
            endcase
        end
    end
endmodule
