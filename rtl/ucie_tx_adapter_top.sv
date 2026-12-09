// Format-2 TX: header/CRC/formatter/replay and retry watchdog.
// NOP Flits are scheduled in Sequence Number Handshake when no payload arrives.
module ucie_tx_adapter_top #(
    parameter int REPLAY_DEPTH=8,
    parameter int REPLAY_TIMEOUT_LIMIT=375,
    parameter int SEQ_HANDSHAKE_LIMIT=128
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
    output logic replay_active_o, output logic replay_start_o,
    output logic format_error_o, output logic replay_overflow_o,
    output logic bad_ack_o, output logic bad_nak_o,
    input logic retry_link_active_i, input logic flit_time_tick_i,
    input logic seq_handshake_active_i, input logic seq_handshake_exit_i,
    input logic flit_sent_i,
    output logic retry_timeout_o, output logic retrain_req_o,
    output logic [8:0] replay_timeout_count_o,
    output logic [7:0] oldest_unacked_seq_o,
    output logic tx_flit_accept_o, output logic [7:0] tx_seq_used_o
);
    logic [15:0] header;
    logic header_valid;
    logic [527:0] crc_message;
    logic [15:0] crc;
    logic formatter_valid, formatter_input_ready, buffer_enqueue_ready;
    logic [543:0] formatted_flit;
    logic decoded_ack_valid, decoded_nak_valid, decoded_protocol_error;
    logic [7:0] decoded_ack_seq, decoded_nak_seq;
    logic retry_ctrl_ready;
    logic timeout_nak_valid, oldest_unacked_valid;
    logic [7:0] timeout_nak_seq;
    logic timeout_accept;
    logic [7:0] handshake_count_unused;
    logic timeout_saturated_unused;
    logic nop_insert, selected_valid;
    logic [1:0] selected_mode;
    logic [511:0] selected_payload;

    assign nop_insert=seq_handshake_active_i && !stream_valid_i;
    assign selected_valid=stream_valid_i || nop_insert;
    assign selected_mode=stream_valid_i ? header_mode_i : 2'b01;
    assign selected_payload=(selected_mode==2'b00) ? payload_i : 512'b0;
    assign tx_seq_used_o=seq_num_i;

    ucie_flit_header_encoder u_header_encoder (
        .mode_i(selected_mode),.stack_id_i(stack_id_i),.seq_num_i(seq_num_i),
        .header_o(header),.header_valid_o(header_valid)
    );
    assign crc_message={selected_payload,header};
    ucie_crc16_gen u_crc_gen(.message_i(crc_message),.crc_o(crc));

    ucie_flit_formatter u_formatter (
        .clk_i,.rst_ni,
        .valid_i(selected_valid && header_valid && (selected_mode<=2'b01)),
        .ready_o(formatter_input_ready),.header_i(header),
        .payload_i(selected_payload),.crc_i(crc),
        .valid_o(formatter_valid),.ready_i(buffer_enqueue_ready),.flit_o(formatted_flit)
    );
    ucie_ack_nak_decoder u_retry_decoder (
        .header_i(retry_header_i),.ack_valid_o(decoded_ack_valid),.ack_seq_o(decoded_ack_seq),
        .nak_valid_o(decoded_nak_valid),.nak_seq_o(decoded_nak_seq),
        .protocol_error_o(decoded_protocol_error)
    );
    assign retry_header_ready_o=retry_ctrl_ready;
    assign retry_protocol_error_o=retry_header_valid_i && retry_header_ready_o && decoded_protocol_error;

    ucie_tx_replay_buffer #(.DEPTH(REPLAY_DEPTH)) u_replay (
        .clk_i,.rst_ni,.enqueue_valid_i(formatter_valid),.enqueue_ready_o(buffer_enqueue_ready),
        .enqueue_flit_i(formatted_flit),
        .ack_valid_i(retry_header_valid_i && decoded_ack_valid),.ack_seq_i(decoded_ack_seq),
        .nak_valid_i(retry_header_valid_i && decoded_nak_valid),.nak_seq_i(decoded_nak_seq),
        .timeout_nak_valid_i(timeout_nak_valid && !retry_header_valid_i),
        .timeout_nak_seq_i(timeout_nak_seq),.retry_ctrl_ready_o(retry_ctrl_ready),
        .tx_valid_o(phy_tx_valid_o),.tx_ready_i(phy_tx_ready_i),.tx_flit_o(phy_tx_flit_o),
        .occupancy_o(replay_occupancy_o),.replay_active_o(replay_active_o),
        .replay_start_o,.oldest_unacked_valid_o(oldest_unacked_valid),
        .oldest_unacked_seq_o(oldest_unacked_seq_o),
        .overflow_o(replay_overflow_o),.bad_ack_o,.bad_nak_o
    );

    ucie_retry_timeout_ctrl #(
        .REPLAY_TIMEOUT_LIMIT(REPLAY_TIMEOUT_LIMIT),
        .SEQ_HANDSHAKE_LIMIT(SEQ_HANDSHAKE_LIMIT)
    ) u_timeout (
        .clk_i,.rst_ni,.link_active_i(retry_link_active_i),.flit_time_tick_i,
        .flit_tx_fire_i(flit_sent_i),
        .ack_or_nak_fire_i(retry_header_valid_i && retry_header_ready_o &&
                           (decoded_ack_valid || decoded_nak_valid)),
        .timeout_replay_accept_i(timeout_accept),
        .outstanding_valid_i(oldest_unacked_valid),
        .oldest_unacked_seq_i(oldest_unacked_seq_o),.replay_busy_i(replay_active_o),
        .seq_handshake_active_i,.seq_handshake_exit_i,
        .timeout_replay_valid_o(timeout_nak_valid),.timeout_replay_seq_o(timeout_nak_seq),
        .replay_timeout_count_o,.seq_handshake_flit_count_o(handshake_count_unused),
        .retrain_req_o,.timeout_saturated_o(timeout_saturated_unused)
    );
    assign timeout_accept=timeout_nak_valid && !retry_header_valid_i && retry_ctrl_ready;
    assign stream_ready_o=formatter_input_ready && header_valid && (selected_mode<=2'b01);
    assign tx_flit_accept_o=selected_valid && stream_ready_o;
    assign format_error_o=stream_valid_i && (!header_valid || (header_mode_i>2'b01));
    assign retry_timeout_o=timeout_nak_valid;
endmodule
