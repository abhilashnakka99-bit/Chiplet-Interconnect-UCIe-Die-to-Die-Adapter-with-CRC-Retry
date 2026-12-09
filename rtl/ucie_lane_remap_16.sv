// Generic 16-lane byte permutation primitive.
// lane_map_i packs one 4-bit source index per destination lane.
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

    genvar g;
    generate
        for (g=0; g<16; g=g+1) begin : gen_lane_select
            assign data_o[g*8 +: 8] =
                select_lane_byte(data_i, lane_map_i[g*4 +: 4]);
        end
    endgenerate

    wire [255:0] pair_collision;
    genvar a,b;
    generate
        for (a=0; a<16; a=a+1) begin : gen_pair_a
            for (b=0; b<16; b=b+1) begin : gen_pair_b
                if (b>a) begin
                    assign pair_collision[a*16+b] =
                        (lane_map_i[a*4 +: 4] == lane_map_i[b*4 +: 4]);
                end else begin
                    assign pair_collision[a*16+b] = 1'b0;
                end
            end
        end
    endgenerate
    assign map_valid_o = ~(|pair_collision);
endmodule
