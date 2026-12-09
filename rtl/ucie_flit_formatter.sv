// UCIe 1.1-inspired 68B Streaming Protocol Flit Formatter (Format 2 subset).
// One-entry elastic buffer. CRC is supplied by a separately verified block.
// Logical byte order: flit_o[7:0] is the first byte; this is not PHY serialization.
module ucie_flit_formatter (
    input logic clk_i, input logic rst_ni,
    input logic valid_i, output logic ready_o,
    input logic [511:0] payload_i,
    input logic [1:0] protocol_id_i, input logic stack_id_i, input logic pds_i,
    input logic [1:0] ack_nak_i, input logic [7:0] seq_num_i,
    input logic [15:0] crc_i,
    output logic valid_o, input logic ready_i, output logic [543:0] flit_o
);
    logic [7:0] header_byte0, header_byte1;
    logic [543:0] flit_d, flit_q;
    logic valid_q;
    always_comb begin
        header_byte0 = {protocol_id_i, stack_id_i, pds_i, seq_num_i[7:4]};
        header_byte1 = {pds_i ? 2'b11 : 2'b00, ack_nak_i, seq_num_i[3:0]};
        flit_d = {crc_i, payload_i, header_byte1, header_byte0};
    end
    assign ready_o = ~valid_q | ready_i;
    assign valid_o = valid_q;
    assign flit_o = flit_q;
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin valid_q <= 1'b0; flit_q <= '0; end
        else if (ready_o) begin
            valid_q <= valid_i;
            if (valid_i) flit_q <= flit_d;
        end
    end
endmodule
