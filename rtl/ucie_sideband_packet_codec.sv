// UCIe 1.1 sideband header/data parity codec.
// CP is bit 62 and DP is bit 63 of the 64-bit header. CP is even parity
// over all header bits except DP; DP is even parity over the data payload.
// For 32-bit payloads the upper 32 data bits are zero padded on the interface.
module ucie_sideband_packet_codec (
    input  logic [63:0] header_i,
    input  logic [63:0] data_i,
    input  logic        data_present_i,
    input  logic        data_32bit_i,
    output logic [63:0] header_encoded_o,
    output logic [63:0] data_encoded_o,
    input  logic [63:0] header_check_i,
    input  logic [63:0] data_check_i,
    input  logic        check_data_present_i,
    input  logic        check_data_32bit_i,
    output logic        header_parity_ok_o,
    output logic        data_parity_ok_o,
    output logic        packet_parity_ok_o
);
    logic [63:0] data_norm_i;
    logic [63:0] data_norm_check;
    logic cp_value, dp_value;

    always_comb begin
        data_norm_i = '0;
        if (data_present_i) begin
            if (data_32bit_i) data_norm_i = {32'b0, data_i[31:0]};
            else data_norm_i = data_i;
        end
        dp_value = data_present_i ? ^data_norm_i : 1'b0;
        cp_value = ^header_i[61:0];
        data_encoded_o = data_norm_i;
        header_encoded_o = {dp_value, cp_value, header_i[61:0]};

        data_norm_check = '0;
        if (check_data_present_i) begin
            if (check_data_32bit_i) data_norm_check = {32'b0, data_check_i[31:0]};
            else data_norm_check = data_check_i;
        end
        header_parity_ok_o = (^header_check_i[62:0]) == 1'b0;
        data_parity_ok_o = (!check_data_present_i && !header_check_i[63]) ||
                           (check_data_present_i && ((^data_norm_check) == header_check_i[63]) &&
                            (!check_data_32bit_i || data_check_i[63:32] == 32'b0));
        packet_parity_ok_o = header_parity_ok_o && data_parity_ok_o;
    end
endmodule
