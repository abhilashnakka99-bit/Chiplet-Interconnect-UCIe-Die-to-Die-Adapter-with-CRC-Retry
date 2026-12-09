// Generic 16-lane byte permutation primitive.
// lane_map_i packs one 4-bit source selector per destination lane.
// The complete output vector is driven by one expression for simulator portability.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output wire  [127:0] data_o,
    output wire          map_valid_o
);
    function automatic logic [7:0] select_lane_byte(
        input logic [127:0] data,
        input logic [3:0] source
    );
        begin
            case (source)
                4'd0: select_lane_byte=data[7:0];
                4'd1: select_lane_byte=data[15:8];
                4'd2: select_lane_byte=data[23:16];
                4'd3: select_lane_byte=data[31:24];
                4'd4: select_lane_byte=data[39:32];
                4'd5: select_lane_byte=data[47:40];
                4'd6: select_lane_byte=data[55:48];
                4'd7: select_lane_byte=data[63:56];
                4'd8: select_lane_byte=data[71:64];
                4'd9: select_lane_byte=data[79:72];
                4'd10: select_lane_byte=data[87:80];
                4'd11: select_lane_byte=data[95:88];
                4'd12: select_lane_byte=data[103:96];
                4'd13: select_lane_byte=data[111:104];
                4'd14: select_lane_byte=data[119:112];
                4'd15: select_lane_byte=data[127:120];
                default: select_lane_byte=8'h00;
            endcase
        end
    endfunction

    assign data_o = {
        select_lane_byte(data_i,lane_map_i[63:60]),
        select_lane_byte(data_i,lane_map_i[59:56]),
        select_lane_byte(data_i,lane_map_i[55:52]),
        select_lane_byte(data_i,lane_map_i[51:48]),
        select_lane_byte(data_i,lane_map_i[47:44]),
        select_lane_byte(data_i,lane_map_i[43:40]),
        select_lane_byte(data_i,lane_map_i[39:36]),
        select_lane_byte(data_i,lane_map_i[35:32]),
        select_lane_byte(data_i,lane_map_i[31:28]),
        select_lane_byte(data_i,lane_map_i[27:24]),
        select_lane_byte(data_i,lane_map_i[23:20]),
        select_lane_byte(data_i,lane_map_i[19:16]),
        select_lane_byte(data_i,lane_map_i[15:12]),
        select_lane_byte(data_i,lane_map_i[11:8]),
        select_lane_byte(data_i,lane_map_i[7:4]),
        select_lane_byte(data_i,lane_map_i[3:0])
    };

    function automatic logic permutation_is_valid(input logic [63:0] map);
        integer i;
        integer j;
        logic duplicate_found;
        begin
            duplicate_found = 1'b0;
            for (i=0; i<16; i=i+1) begin
                for (j=i+1; j<16; j=j+1) begin
                    if (map[i*4 +: 4] == map[j*4 +: 4])
                        duplicate_found = 1'b1;
                end
            end
            permutation_is_valid = !duplicate_found;
        end
    endfunction

    assign map_valid_o = permutation_is_valid(lane_map_i);
endmodule
