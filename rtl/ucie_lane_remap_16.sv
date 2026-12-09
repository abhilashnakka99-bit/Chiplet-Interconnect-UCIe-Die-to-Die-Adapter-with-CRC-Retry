// 16-lane byte remapper with strict permutation validation.
// lane_map_i[dst*4 +: 4] selects the source byte lane for destination dst.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output wire  [127:0] data_o,
    output wire          map_valid_o
);
    wire [4:0] source_select_count [0:15];
    wire [15:0] source_used;

    // For each possible source lane, count how many destination selectors
    // request it. A true permutation has exactly one request for each source.
    generate
        for (genvar src = 0; src < 16; src++) begin : g_source_count
            assign source_select_count[src] =
                {4'b0,(lane_map_i[3:0] == 4'(src))} +
                {4'b0,(lane_map_i[7:4] == 4'(src))} +
                {4'b0,(lane_map_i[11:8] == 4'(src))} +
                {4'b0,(lane_map_i[15:12] == 4'(src))} +
                {4'b0,(lane_map_i[19:16] == 4'(src))} +
                {4'b0,(lane_map_i[23:20] == 4'(src))} +
                {4'b0,(lane_map_i[27:24] == 4'(src))} +
                {4'b0,(lane_map_i[31:28] == 4'(src))} +
                {4'b0,(lane_map_i[35:32] == 4'(src))} +
                {4'b0,(lane_map_i[39:36] == 4'(src))} +
                {4'b0,(lane_map_i[43:40] == 4'(src))} +
                {4'b0,(lane_map_i[47:44] == 4'(src))} +
                {4'b0,(lane_map_i[51:48] == 4'(src))} +
                {4'b0,(lane_map_i[55:52] == 4'(src))} +
                {4'b0,(lane_map_i[59:56] == 4'(src))} +
                {4'b0,(lane_map_i[63:60] == 4'(src))};
            assign source_used[src] = (source_select_count[src] == 5'd1);
        end
    endgenerate
    assign map_valid_o = &source_used;

    // Destination byte muxes.
    assign data_o[7:0] = map_valid_o ? (data_i >> {lane_map_i[3:0],3'b000}) : 8'h00;
    assign data_o[15:8] = map_valid_o ? (data_i >> {lane_map_i[7:4],3'b000}) : 8'h00;
    assign data_o[23:16] = map_valid_o ? (data_i >> {lane_map_i[11:8],3'b000}) : 8'h00;
    assign data_o[31:24] = map_valid_o ? (data_i >> {lane_map_i[15:12],3'b000}) : 8'h00;
    assign data_o[39:32] = map_valid_o ? (data_i >> {lane_map_i[19:16],3'b000}) : 8'h00;
    assign data_o[47:40] = map_valid_o ? (data_i >> {lane_map_i[23:20],3'b000}) : 8'h00;
    assign data_o[55:48] = map_valid_o ? (data_i >> {lane_map_i[27:24],3'b000}) : 8'h00;
    assign data_o[63:56] = map_valid_o ? (data_i >> {lane_map_i[31:28],3'b000}) : 8'h00;
    assign data_o[71:64] = map_valid_o ? (data_i >> {lane_map_i[35:32],3'b000}) : 8'h00;
    assign data_o[79:72] = map_valid_o ? (data_i >> {lane_map_i[39:36],3'b000}) : 8'h00;
    assign data_o[87:80] = map_valid_o ? (data_i >> {lane_map_i[43:40],3'b000}) : 8'h00;
    assign data_o[95:88] = map_valid_o ? (data_i >> {lane_map_i[47:44],3'b000}) : 8'h00;
    assign data_o[103:96] = map_valid_o ? (data_i >> {lane_map_i[51:48],3'b000}) : 8'h00;
    assign data_o[111:104] = map_valid_o ? (data_i >> {lane_map_i[55:52],3'b000}) : 8'h00;
    assign data_o[119:112] = map_valid_o ? (data_i >> {lane_map_i[59:56],3'b000}) : 8'h00;
    assign data_o[127:120] = map_valid_o ? (data_i >> {lane_map_i[63:60],3'b000}) : 8'h00;
endmodule
