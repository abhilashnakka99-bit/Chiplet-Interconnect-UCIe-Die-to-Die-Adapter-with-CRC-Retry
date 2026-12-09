// 16-lane byte remapper.
// lane_map_i[dst*4 +: 4] selects the source byte lane for destination lane dst.
// A legal map is a permutation of all 16 source lanes.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output logic [127:0] data_o,
    output logic         map_valid_o
);
    logic [15:0] seen_lanes;

    // Validate the selectors with an explicit case table. In particular,
    // selector values 8..15 remain unsigned four-bit case items.
    always_comb begin
        seen_lanes = '0;
        map_valid_o = 1'b1;
        for (int dst = 0; dst < 16; dst++) begin
            case (lane_map_i[dst*4 +: 4])
                4'd0:  begin if (seen_lanes[0])  map_valid_o=1'b0; seen_lanes[0]=1'b1; end
                4'd1:  begin if (seen_lanes[1])  map_valid_o=1'b0; seen_lanes[1]=1'b1; end
                4'd2:  begin if (seen_lanes[2])  map_valid_o=1'b0; seen_lanes[2]=1'b1; end
                4'd3:  begin if (seen_lanes[3])  map_valid_o=1'b0; seen_lanes[3]=1'b1; end
                4'd4:  begin if (seen_lanes[4])  map_valid_o=1'b0; seen_lanes[4]=1'b1; end
                4'd5:  begin if (seen_lanes[5])  map_valid_o=1'b0; seen_lanes[5]=1'b1; end
                4'd6:  begin if (seen_lanes[6])  map_valid_o=1'b0; seen_lanes[6]=1'b1; end
                4'd7:  begin if (seen_lanes[7])  map_valid_o=1'b0; seen_lanes[7]=1'b1; end
                4'd8:  begin if (seen_lanes[8])  map_valid_o=1'b0; seen_lanes[8]=1'b1; end
                4'd9:  begin if (seen_lanes[9])  map_valid_o=1'b0; seen_lanes[9]=1'b1; end
                4'd10: begin if (seen_lanes[10]) map_valid_o=1'b0; seen_lanes[10]=1'b1; end
                4'd11: begin if (seen_lanes[11]) map_valid_o=1'b0; seen_lanes[11]=1'b1; end
                4'd12: begin if (seen_lanes[12]) map_valid_o=1'b0; seen_lanes[12]=1'b1; end
                4'd13: begin if (seen_lanes[13]) map_valid_o=1'b0; seen_lanes[13]=1'b1; end
                4'd14: begin if (seen_lanes[14]) map_valid_o=1'b0; seen_lanes[14]=1'b1; end
                4'd15: begin if (seen_lanes[15]) map_valid_o=1'b0; seen_lanes[15]=1'b1; end
                default: map_valid_o=1'b0;
            endcase
        end
    end

    // Byte-select muxes. Invalid maps produce an all-zero output.
    always_comb begin
        data_o = '0;
        for (int dst = 0; dst < 16; dst++) begin
            case (lane_map_i[dst*4 +: 4])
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
                default: data_o[dst*8 +: 8] = 8'h00;
            endcase
        end
        if (!map_valid_o)
            data_o = '0;
    end
endmodule
