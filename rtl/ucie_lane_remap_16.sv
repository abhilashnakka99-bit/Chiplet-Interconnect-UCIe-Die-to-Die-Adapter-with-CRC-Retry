// Diagnostic pass-through for checking the testbench instance/port binding.
module ucie_lane_remap_16 (
    input logic [127:0] data_i,
    input logic [63:0] lane_map_i,
    output wire [127:0] data_o,
    output wire map_valid_o
);
    assign data_o=data_i;
    assign map_valid_o=1'b1;
endmodule
