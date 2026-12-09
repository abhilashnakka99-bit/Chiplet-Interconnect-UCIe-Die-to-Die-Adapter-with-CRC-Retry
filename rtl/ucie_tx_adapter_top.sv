// Synthesizable logical TX adapter slice: header -> CRC -> flit -> replay queue.
// Implements a selected Format 2 DATA/NOP transmit subset, not full UCIe.
module ucie_tx_adapter_top #(
    parameter int REPLAY_DEPTH=8
) (
    input logic clk_i, input logic rst_ni,
    input logic stream_valid_i, output logic stream_ready_o,
    input logic [1:0] header_mode_i,
    input logic stack_id_i, input logic [7:0] seq_num_i,
    input logic [511:0] payload_i,
    input logic retry_header_valid_i, output logic retry_header_ready_o,
    input logic [15:0] retry_header_i, output logic retry_protocol_error_o,
    output logic phy_tx_valid_o, input logic phy_tx_ready_i,
    output logic [543:0] phy_tx_flit_o,
    output logic [$clog2(REPLAY_DEPTH+1)-1:0] replay_occupancy_o,
    output logic replay_active_o, output logic format_error_o,
    output logic replay_overflow_o, output logic bad_ack_o, output logic bad_nak_o
);
    logic [15:0] header;
    logic header_valid;
    logic [527:0] crc_message;
    logic [511:0] payload_for_flit;
    logic [15:0] crc;
    logic formatter_valid, formatter_input_ready, buffer_enqueue_ready;
    logic [543:0] formatted_flit;
    logic decoded_ack_valid, decoded_nak_valid, decoded_protocol_error;
    logic [7:0] decoded_ack_seq, decoded_nak_seq;
    logic retry_ctrl_ready;

    ucie_flit_header_encoder u_header_encoder (
        .mode_i(header_mode_i), .stack_id_i(stack_id_i), .seq_num_i(seq_num_i),
        .header_o(header), .header_valid_o(header_valid)
    );
    assign payload_for_flit=(header_mode_i==2'b00) ? payload_i : 512'b0;
    assign crc_message={payload_for_flit,header};
    ucie_crc16_gen u_crc_gen (.message_i(crc_message),.crc_o(crc));

    ucie_flit_formatter u_formatter (
        .clk_i(clk_i), .rst_ni(rst_ni),
        .valid_i(stream_valid_i && header_valid && (header_mode_i<=2'b01)),
        .ready_o(formatter_input_ready),
        .header_i(header), .payload_i(payload_for_flit), .crc_i(crc),
        .valid_o(formatter_valid), .ready_i(buffer_enqueue_ready),
        .flit_o(formatted_flit)
    );

    ucie_ack_nak_decoder u_retry_decoder (
        .header_i(retry_header_i),
        .ack_valid_o(decoded_ack_valid), .ack_seq_o(decoded_ack_seq),
        .nak_valid_o(decoded_nak_valid), .nak_seq_o(decoded_nak_seq),
        .protocol_error_o(decoded_protocol_error)
    );
    assign retry_header_ready_o=retry_ctrl_ready;
    assign retry_protocol_error_o=retry_header_valid_i && retry_header_ready_o && decoded_protocol_error;

    ucie_tx_replay_buffer #(.DEPTH(REPLAY_DEPTH)) u_replay_buffer (
        .clk_i(clk_i), .rst_ni(rst_ni),
        .enqueue_valid_i(formatter_valid), .enqueue_ready_o(buffer_enqueue_ready),
        .enqueue_flit_i(formatted_flit),
        .ack_valid_i(retry_header_valid_i && decoded_ack_valid), .ack_seq_i(decoded_ack_seq),
        .nak_valid_i(retry_header_valid_i && decoded_nak_valid), .nak_seq_i(decoded_nak_seq),
        .retry_ctrl_ready_o(retry_ctrl_ready),
        .tx_valid_o(phy_tx_valid_o), .tx_ready_i(phy_tx_ready_i),
        .tx_flit_o(phy_tx_flit_o), .occupancy_o(replay_occupancy_o),
        .replay_active_o(replay_active_o), .overflow_o(replay_overflow_o),
        .bad_ack_o(bad_ack_o), .bad_nak_o(bad_nak_o)
    );
    assign stream_ready_o=formatter_input_ready && header_valid && (header_mode_i<=2'b01);
    assign format_error_o=stream_valid_i && (!header_valid || (header_mode_i>2'b01));
endmodule
