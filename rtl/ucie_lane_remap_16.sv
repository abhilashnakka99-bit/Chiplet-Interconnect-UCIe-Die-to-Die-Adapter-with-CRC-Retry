// 16-lane byte remapper.
// lane_map_i[dst*4 +: 4] selects the source byte lane for destination lane dst.
// Valid is asserted only if all 16 source lanes are selected exactly once.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output wire  [127:0] data_o,
    output wire          map_valid_o
);
    // Explicit fixed slices avoid simulator/elaboration ambiguity with
    // genvar-based variable part-selects on packed lane_map_i.
    wire [15:0] m0,m1,m2,m3,m4,m5,m6,m7,m8,m9,m10,m11,m12,m13,m14,m15;
    wire [15:0] coverage_mask;

    assign m0  = 16'h0001 << lane_map_i[3:0];
    assign m1  = 16'h0001 << lane_map_i[7:4];
    assign m2  = 16'h0001 << lane_map_i[11:8];
    assign m3  = 16'h0001 << lane_map_i[15:12];
    assign m4  = 16'h0001 << lane_map_i[19:16];
    assign m5  = 16'h0001 << lane_map_i[23:20];
    assign m6  = 16'h0001 << lane_map_i[27:24];
    assign m7  = 16'h0001 << lane_map_i[31:28];
    assign m8  = 16'h0001 << lane_map_i[35:32];
    assign m9  = 16'h0001 << lane_map_i[39:36];
    assign m10 = 16'h0001 << lane_map_i[43:40];
    assign m11 = 16'h0001 << lane_map_i[47:44];
    assign m12 = 16'h0001 << lane_map_i[51:48];
    assign m13 = 16'h0001 << lane_map_i[55:52];
    assign m14 = 16'h0001 << lane_map_i[59:56];
    assign m15 = 16'h0001 << lane_map_i[63:60];

    assign coverage_mask =
        m0 | m1 | m2 | m3 | m4 | m5 | m6 | m7 |
        m8 | m9 | m10 | m11 | m12 | m13 | m14 | m15;

    // With 16 selectors for 16 possible source indices, full coverage
    // guarantees a one-to-one permutation (a duplicate would leave a hole).
    assign map_valid_o = (coverage_mask == 16'hffff);

    // Explicit source-byte selects. The shift amount is selector * 8;
    // assignment to each 8-bit destination lane keeps the selected byte.
    assign data_o[7:0]     = map_valid_o ? (data_i >> {lane_map_i[3:0],3'b000})   : 8'h00;
    assign data_o[15:8]    = map_valid_o ? (data_i >> {lane_map_i[7:4],3'b000})   : 8'h00;
    assign data_o[23:16]   = map_valid_o ? (data_i >> {lane_map_i[11:8],3'b000})  : 8'h00;
    assign data_o[31:24]   = map_valid_o ? (data_i >> {lane_map_i[15:12],3'b000}) : 8'h00;
    assign data_o[39:32]   = map_valid_o ? (data_i >> {lane_map_i[19:16],3'b000}) : 8'h00;
    assign data_o[47:40]   = map_valid_o ? (data_i >> {lane_map_i[23:20],3'b000}) : 8'h00;
    assign data_o[55:48]   = map_valid_o ? (data_i >> {lane_map_i[27:24],3'b000}) : 8'h00;
    assign data_o[63:56]   = map_valid_o ? (data_i >> {lane_map_i[31:28],3'b000}) : 8'h00;
    assign data_o[71:64]   = map_valid_o ? (data_i >> {lane_map_i[35:32],3'b000}) : 8'h00;
    assign data_o[79:72]   = map_valid_o ? (data_i >> {lane_map_i[39:36],3'b000}) : 8'h00;
    assign data_o[87:80]   = map_valid_o ? (data_i >> {lane_map_i[43:40],3'b000}) : 8'h00;
    assign data_o[95:88]   = map_valid_o ? (data_i >> {lane_map_i[47:44],3'b000}) : 8'h00;
    assign data_o[103:96]  = map_valid_o ? (data_i >> {lane_map_i[51:48],3'b000}) : 8'h00;
    assign data_o[111:104] = map_valid_o ? (data_i >> {lane_map_i[55:52],3'b000}) : 8'h00;
    assign data_o[119:112] = map_valid_o ? (data_i >> {lane_map_i[59:56],3'b000}) : 8'h00;
    assign data_o[127:120] = map_valid_o ? (data_i >> {lane_map_i[63:60],3'b000}) : 8'h00;
endmodule
