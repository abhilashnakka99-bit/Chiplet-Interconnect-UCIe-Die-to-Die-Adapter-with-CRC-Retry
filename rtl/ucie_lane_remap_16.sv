// Generic 16-lane byte permutation primitive.
// lane_map_i packs one source-lane index (4b) per destination lane.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output logic [127:0] data_o,
    output logic         map_valid_o
);
    genvar g;
    generate
        for (g=0; g<16; g=g+1) begin : gen_lane_select
            always_comb begin
                case (lane_map_i[g*4 +: 4])
                    4'd0:  data_o[g*8 +: 8] = data_i[7:0];
                    4'd1:  data_o[g*8 +: 8] = data_i[15:8];
                    4'd2:  data_o[g*8 +: 8] = data_i[23:16];
                    4'd3:  data_o[g*8 +: 8] = data_i[31:24];
                    4'd4:  data_o[g*8 +: 8] = data_i[39:32];
                    4'd5:  data_o[g*8 +: 8] = data_i[47:40];
                    4'd6:  data_o[g*8 +: 8] = data_i[55:48];
                    4'd7:  data_o[g*8 +: 8] = data_i[63:56];
                    4'd8:  data_o[g*8 +: 8] = data_i[71:64];
                    4'd9:  data_o[g*8 +: 8] = data_i[79:72];
                    4'd10: data_o[g*8 +: 8] = data_i[87:80];
                    4'd11: data_o[g*8 +: 8] = data_i[95:88];
                    4'd12: data_o[g*8 +: 8] = data_i[103:96];
                    4'd13: data_o[g*8 +: 8] = data_i[111:104];
                    4'd14: data_o[g*8 +: 8] = data_i[119:112];
                    4'd15: data_o[g*8 +: 8] = data_i[127:120];
                    default: data_o[g*8 +: 8] = 8'h00;
                endcase
            end
        end
    endgenerate

    always_comb begin : p_validate_map
        integer dst;
        logic [3:0] src;
        logic [15:0] seen;
        logic [15:0] mask;
        seen = 16'h0000;
        mask = 16'h0000;
        map_valid_o = 1'b1;
        for (dst=0; dst<16; dst=dst+1) begin
            src = lane_map_i[dst*4 +: 4];
            mask = 16'h0001 << src;
            if ((seen & mask) != 16'h0000)
                map_valid_o = 1'b0;
            seen = seen | mask;
        end
        if (seen != 16'hFFFF)
            map_valid_o = 1'b0;
    end
endmodule
