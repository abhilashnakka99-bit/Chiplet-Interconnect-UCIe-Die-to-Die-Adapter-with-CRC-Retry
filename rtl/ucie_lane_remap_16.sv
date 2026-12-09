// 16-lane byte remapper with strict permutation validation.
// lane_map_i[dst*4 +: 4] selects the source byte lane for destination dst.
module ucie_lane_remap_16 (
    input  logic [127:0] data_i,
    input  logic [63:0]  lane_map_i,
    output wire  [127:0] data_o,
    output wire          map_valid_o
);
    wire [3:0] s0;
    assign s0 = lane_map_i[3:0];
    wire [3:0] s1;
    assign s1 = lane_map_i[7:4];
    wire [3:0] s2;
    assign s2 = lane_map_i[11:8];
    wire [3:0] s3;
    assign s3 = lane_map_i[15:12];
    wire [3:0] s4;
    assign s4 = lane_map_i[19:16];
    wire [3:0] s5;
    assign s5 = lane_map_i[23:20];
    wire [3:0] s6;
    assign s6 = lane_map_i[27:24];
    wire [3:0] s7;
    assign s7 = lane_map_i[31:28];
    wire [3:0] s8;
    assign s8 = lane_map_i[35:32];
    wire [3:0] s9;
    assign s9 = lane_map_i[39:36];
    wire [3:0] s10;
    assign s10 = lane_map_i[43:40];
    wire [3:0] s11;
    assign s11 = lane_map_i[47:44];
    wire [3:0] s12;
    assign s12 = lane_map_i[51:48];
    wire [3:0] s13;
    assign s13 = lane_map_i[55:52];
    wire [3:0] s14;
    assign s14 = lane_map_i[59:56];
    wire [3:0] s15;
    assign s15 = lane_map_i[63:60];

    // Sixteen distinct 4-bit selectors imply a one-to-one permutation of
    // the sixteen available lanes. Use fixed-slice pairwise checks so that
    // this validity path contains no dynamic indexing or shift operators.
    assign map_valid_o =
        (s0 != s1) &&
        (s0 != s2) &&
        (s0 != s3) &&
        (s0 != s4) &&
        (s0 != s5) &&
        (s0 != s6) &&
        (s0 != s7) &&
        (s0 != s8) &&
        (s0 != s9) &&
        (s0 != s10) &&
        (s0 != s11) &&
        (s0 != s12) &&
        (s0 != s13) &&
        (s0 != s14) &&
        (s0 != s15) &&
        (s1 != s2) &&
        (s1 != s3) &&
        (s1 != s4) &&
        (s1 != s5) &&
        (s1 != s6) &&
        (s1 != s7) &&
        (s1 != s8) &&
        (s1 != s9) &&
        (s1 != s10) &&
        (s1 != s11) &&
        (s1 != s12) &&
        (s1 != s13) &&
        (s1 != s14) &&
        (s1 != s15) &&
        (s2 != s3) &&
        (s2 != s4) &&
        (s2 != s5) &&
        (s2 != s6) &&
        (s2 != s7) &&
        (s2 != s8) &&
        (s2 != s9) &&
        (s2 != s10) &&
        (s2 != s11) &&
        (s2 != s12) &&
        (s2 != s13) &&
        (s2 != s14) &&
        (s2 != s15) &&
        (s3 != s4) &&
        (s3 != s5) &&
        (s3 != s6) &&
        (s3 != s7) &&
        (s3 != s8) &&
        (s3 != s9) &&
        (s3 != s10) &&
        (s3 != s11) &&
        (s3 != s12) &&
        (s3 != s13) &&
        (s3 != s14) &&
        (s3 != s15) &&
        (s4 != s5) &&
        (s4 != s6) &&
        (s4 != s7) &&
        (s4 != s8) &&
        (s4 != s9) &&
        (s4 != s10) &&
        (s4 != s11) &&
        (s4 != s12) &&
        (s4 != s13) &&
        (s4 != s14) &&
        (s4 != s15) &&
        (s5 != s6) &&
        (s5 != s7) &&
        (s5 != s8) &&
        (s5 != s9) &&
        (s5 != s10) &&
        (s5 != s11) &&
        (s5 != s12) &&
        (s5 != s13) &&
        (s5 != s14) &&
        (s5 != s15) &&
        (s6 != s7) &&
        (s6 != s8) &&
        (s6 != s9) &&
        (s6 != s10) &&
        (s6 != s11) &&
        (s6 != s12) &&
        (s6 != s13) &&
        (s6 != s14) &&
        (s6 != s15) &&
        (s7 != s8) &&
        (s7 != s9) &&
        (s7 != s10) &&
        (s7 != s11) &&
        (s7 != s12) &&
        (s7 != s13) &&
        (s7 != s14) &&
        (s7 != s15) &&
        (s8 != s9) &&
        (s8 != s10) &&
        (s8 != s11) &&
        (s8 != s12) &&
        (s8 != s13) &&
        (s8 != s14) &&
        (s8 != s15) &&
        (s9 != s10) &&
        (s9 != s11) &&
        (s9 != s12) &&
        (s9 != s13) &&
        (s9 != s14) &&
        (s9 != s15) &&
        (s10 != s11) &&
        (s10 != s12) &&
        (s10 != s13) &&
        (s10 != s14) &&
        (s10 != s15) &&
        (s11 != s12) &&
        (s11 != s13) &&
        (s11 != s14) &&
        (s11 != s15) &&
        (s12 != s13) &&
        (s12 != s14) &&
        (s12 != s15) &&
        (s13 != s14) &&
        (s13 != s15) &&
        (s14 != s15);

    // Fixed destination slices; each source selector chooses one byte.
    assign data_o[7:0] = map_valid_o ? (data_i >> {s0,3'b000}) : 8'h00;
    assign data_o[15:8] = map_valid_o ? (data_i >> {s1,3'b000}) : 8'h00;
    assign data_o[23:16] = map_valid_o ? (data_i >> {s2,3'b000}) : 8'h00;
    assign data_o[31:24] = map_valid_o ? (data_i >> {s3,3'b000}) : 8'h00;
    assign data_o[39:32] = map_valid_o ? (data_i >> {s4,3'b000}) : 8'h00;
    assign data_o[47:40] = map_valid_o ? (data_i >> {s5,3'b000}) : 8'h00;
    assign data_o[55:48] = map_valid_o ? (data_i >> {s6,3'b000}) : 8'h00;
    assign data_o[63:56] = map_valid_o ? (data_i >> {s7,3'b000}) : 8'h00;
    assign data_o[71:64] = map_valid_o ? (data_i >> {s8,3'b000}) : 8'h00;
    assign data_o[79:72] = map_valid_o ? (data_i >> {s9,3'b000}) : 8'h00;
    assign data_o[87:80] = map_valid_o ? (data_i >> {s10,3'b000}) : 8'h00;
    assign data_o[95:88] = map_valid_o ? (data_i >> {s11,3'b000}) : 8'h00;
    assign data_o[103:96] = map_valid_o ? (data_i >> {s12,3'b000}) : 8'h00;
    assign data_o[111:104] = map_valid_o ? (data_i >> {s13,3'b000}) : 8'h00;
    assign data_o[119:112] = map_valid_o ? (data_i >> {s14,3'b000}) : 8'h00;
    assign data_o[127:120] = map_valid_o ? (data_i >> {s15,3'b000}) : 8'h00;
endmodule
