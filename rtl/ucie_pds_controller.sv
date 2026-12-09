// PDS marker/header generation and zero-padding calculation helper.
// Does not serialize or insert the variable-length PDS into a byte stream.
module ucie_pds_controller (
    input logic pds_valid_i, output logic pds_ready_o,
    input logic pds_ready_i, input logic stack_id_i,
    input logic [7:0] next_tx_seq_i,
    input logic [7:0] byte_position_mod256_i,
    output logic pds_valid_o, output logic [15:0] pds_header_o,
    output logic [5:0] pad_bytes_to_64_o,
    output logic [2:0] zero_64b_chunks_o
);
    logic [7:0] pds_seq, after_header_mod256, pad_calc;
    logic [7:0] aligned_mod256, after_two_chunks_mod256, extra_chunks;
    always_comb begin
        pds_seq = ~(next_tx_seq_i - 8'd1);
        // Byte 0: Adapter NOP protocol ID, Stack ID, PDS flag, S[7:4].
        // Byte 1: PDS header type 11, ACK/NAK 00, S[3:0].
        pds_header_o = {2'b11,2'b00,pds_seq[3:0],
                        2'b00,stack_id_i,1'b1,pds_seq[7:4]};
        pds_valid_o = pds_valid_i;
        pds_ready_o = pds_ready_i;
        after_header_mod256 = byte_position_mod256_i + 8'd2;
        pad_calc = (8'd64 - after_header_mod256[5:0]) & 8'h3F;
        aligned_mod256 = after_header_mod256 + pad_calc;
        after_two_chunks_mod256 = aligned_mod256 + 8'd128;
        extra_chunks = (after_two_chunks_mod256 == 8'd0) ? 8'd0
                     : (8'd4 - (after_two_chunks_mod256 >> 6));
        pad_bytes_to_64_o = pad_calc[5:0];
        zero_64b_chunks_o = 3'd2 + extra_chunks[2:0];
    end
endmodule
