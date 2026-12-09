// Generic 16-lane byte permutation primitive.
// lane_map_i packs one 4-bit source index for each destination lane.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output logic [127:0] data_o,
    output logic         map_valid_o
);
    always_comb begin : p_lane_remap
        integer dst;
        logic [3:0] src_index;
        logic [15:0] seen;
        data_o = '0;
        seen = '0;
        map_valid_o = 1'b1;
        for (dst=0; dst<16; dst=dst+1) begin
            src_index = lane_map_i[dst*4 +: 4];
            if (seen[src_index])
                map_valid_o = 1'b0;
            seen[src_index] = 1'b1;
            case (src_index)
                4'd0:  data_o[dst*8 +: 8] = data_i[7:0];
                4'd1:  data_o[dst*8 +: 8] = data_i[15:8];
                4'd2:  data_o[dst*8 +: 8] = data_i[23:16];
                4'd3:  data_o[dst*8 +: 8] = data_i[31:24];
                4'd4:  data_o[dst*8 +: 8] = data_i[39:32];
                4'd5:  data_o[dst*8 +: 8] = data_i[47:40];
                4'd6:  data_o[dst*8 +: 8] = data_i[55:48];
                4'd7:  data_o[dst*8 +: 8] = data_i[63:56];
                4'd8:  data_o[dst*8 +: 8] = data_i[71:64];
                4'd9:  data_o[dst*8 +: 8] = data_i[79:72];
                4'd10: data_o[dst*8 +: 8] = data_i[87:80];
                4'd11: data_o[dst*8 +: 8] = data_i[95:88];
                4'd12: data_o[dst*8 +: 8] = data_i[103:96];
                4'd13: data_o[dst*8 +: 8] = data_i[111:104];
                4'd14: data_o[dst*8 +: 8] = data_i[119:112];
                4'd15: data_o[dst*8 +: 8] = data_i[127:120];
                default: begin
                    data_o[dst*8 +: 8] = 8'h00;
                    map_valid_o = 1'b0;
                end
            endcase
        end
    end
endmodule
