// Single-stack UCIe Format-2 adapter datapath.
 // FDI 64B payload -> sequence/header/CRC/replay -> continuous RDI stream.
 // RDI stream -> PDS stripping/flit reassembly/CRC -> FDI payload.
module ucie_fdi_rdi_adapter #(
    parameter int REPLAY_DEPTH=8,
    parameter int REPLAY_TIMEOUT_LIMIT=375,
    parameter int SEQ_HANDSHAKE_LIMIT=128,
    parameter logic [7:0] INITIAL_TX_SEQUENCE=8'h01
) (
    input logic clk_i, input logic rst_ni,
    input logic [3:0] fdi_lp_state_req_i, input logic fdi_lp_linkerror_i,
    input logic [3:0] rdi_pl_state_sts_i, input logic rdi_pl_inband_pres_i,
    input logic adapter_linkerror_i, input logic adapter_params_done_i,
    output logic [3:0] rdi_lp_state_req_o, output logic rdi_lp_linkerror_o,
    output logic [3:0] fdi_pl_state_sts_o, output logic fdi_pl_inband_pres_o,

    input logic fdi_tx_valid_i, output logic fdi_tx_ready_o,
    input logic [511:0] fdi_tx_payload_i, input logic fdi_tx_stack_i,
    input logic [1:0] fdi_tx_mode_i,
    input logic pds_req_i, output logic pds_ready_o,
    input logic retry_header_valid_i, output logic retry_header_ready_o,
    input logic [15:0] retry_header_i, output logic retry_protocol_error_o,
    input logic flit_time_tick_i, input logic seq_handshake_active_i,
    input logic seq_handshake_exit_i, output logic retry_timeout_o,
    output logic retrain_req_o,

    input logic rdi_tx_ready_i, output logic rdi_tx_valid_o,
    output logic [7:0] rdi_tx_data_o, output logic [7:0] rdi_tx_stream_pos_o,
    input logic rdi_rx_valid_i, output logic rdi_rx_ready_o,
    input logic [7:0] rdi_rx_data_i, input logic retry_enabled_i,
    input logic [7:0] next_rx_seq_i,
    input logic fdi_rx_ready_i, output logic fdi_rx_valid_o,
    output logic [511:0] fdi_rx_payload_o,
    output logic rx_crc_error_o, output logic pds_seen_o,
    output logic framing_error_o, output logic format_error_o,
    output logic tx_replay_overflow_o,
    output logic [7:0] tx_sequence_debug_o
);
    logic tx_enable, rx_enable, state_error;
    logic [7:0] tx_seq_q;
    logic tx_seq_allocate;
    logic tx_stream_ready, flit_valid, flit_ready, pds_done, flit_sent;
    logic [543:0] tx_flit, rx_flit;
    logic rx_flit_valid, rx_flit_ready, rx_byte_ready;
    logic [15:0] rx_header;
    logic [511:0] rx_payload;
    logic rx_payload_valid, rx_payload_ready;
    logic [8:0] retry_timeout_count_unused;
    logic [7:0] oldest_seq_unused;
    logic replay_active, replay_start;
    logic implicit_pds_pending_q, retrain_q, retrain_start;
    logic tx_flit_accept, retry_retrain_req;

    ucie_fdi_rdi_state_bridge u_state (
        .clk_i,.rst_ni,.fdi_lp_state_req_i,.fdi_lp_linkerror_i,
        .rdi_pl_state_sts_i,.rdi_pl_inband_pres_i,
        .adapter_linkerror_i(adapter_linkerror_i || format_error_o ||
                             framing_error_o || tx_replay_overflow_o),
        .adapter_params_done_i,.adapter_retrain_req_i(retry_retrain_req),
        .rdi_lp_state_req_o,.rdi_lp_linkerror_o,.fdi_pl_state_sts_o,
        .fdi_pl_inband_pres_o,.tx_enable_o(tx_enable),.rx_enable_o(rx_enable),
        .state_error_o(state_error)
    );

    ucie_seq_counter #(.INITIAL_SEQUENCE(INITIAL_TX_SEQUENCE)) u_tx_sequence (
        .clk_i,.rst_ni,.allocate_i(tx_seq_allocate),.sequence_o(tx_seq_q)
    );
    assign tx_sequence_debug_o=tx_seq_q;
    assign retrain_start=(rdi_pl_state_sts_i==4'hB) && !retrain_q;

    ucie_tx_adapter_top #(
        .REPLAY_DEPTH(REPLAY_DEPTH),
        .REPLAY_TIMEOUT_LIMIT(REPLAY_TIMEOUT_LIMIT),
        .SEQ_HANDSHAKE_LIMIT(SEQ_HANDSHAKE_LIMIT)
    ) u_tx (
        .clk_i,.rst_ni,
        .stream_valid_i(fdi_tx_valid_i && tx_enable),
        .stream_ready_o(tx_stream_ready),.header_mode_i(fdi_tx_mode_i),
        .stack_id_i(fdi_tx_stack_i),.seq_num_i(tx_seq_q),.payload_i(fdi_tx_payload_i),
        .retry_header_valid_i,.retry_header_ready_o,.retry_header_i,.retry_protocol_error_o,
        .phy_tx_valid_o(flit_valid),.phy_tx_ready_i(flit_ready),.phy_tx_flit_o(tx_flit),
        .replay_occupancy_o(),.replay_active_o(replay_active),.replay_start_o(replay_start),
        .format_error_o(format_error_o),.replay_overflow_o(tx_replay_overflow_o),
        .bad_ack_o(),.bad_nak_o(),.retry_link_active_i(tx_enable),
        .flit_time_tick_i,.seq_handshake_active_i,.seq_handshake_exit_i,
        .flit_sent_i(flit_sent),.retry_timeout_o,.retrain_req_o(retry_retrain_req),
        .replay_timeout_count_o(retry_timeout_count_unused),
        .oldest_unacked_seq_o(oldest_seq_unused),.tx_flit_accept_o(tx_flit_accept),
        .tx_seq_used_o()
    );
    assign fdi_tx_ready_o=tx_enable && tx_stream_ready;
    assign tx_seq_allocate=tx_flit_accept && tx_enable;

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if(!rst_ni) begin
            implicit_pds_pending_q<=1'b0;
            retrain_q<=1'b0;
        end else begin
            retrain_q<=(rdi_pl_state_sts_i==4'hB);
            if(replay_start || retrain_start)
                implicit_pds_pending_q<=1'b1;
            else if(implicit_pds_pending_q && pds_ready_o)
                implicit_pds_pending_q<=1'b0;
        end
    end

    ucie_pds_stream_tx u_pds_tx (
        .clk_i,.rst_ni,.flit_valid_i(flit_valid),.flit_ready_o(flit_ready),.flit_i(tx_flit),
        .pds_req_i(pds_req_i && tx_enable),.implicit_pds_req_i(implicit_pds_pending_q),
        .pds_ready_o,.stack_id_i(fdi_tx_stack_i),.next_tx_seq_i(tx_seq_q),
        .rdi_valid_o(rdi_tx_valid_o),.rdi_ready_i(rdi_tx_ready_i),
        .rdi_data_o(rdi_tx_data_o),.pds_done_o(pds_done),.flit_sent_o(flit_sent),
        .stream_pos_mod256_o(rdi_tx_stream_pos_o),.stream_idle_o()
    );

    ucie_rdi_stream_rx u_rdi_rx (
        .clk_i,.rst_ni,.rdi_valid_i(rdi_rx_valid_i && rx_enable),
        .rdi_ready_o(rx_byte_ready),.rdi_data_i(rdi_rx_data_i),
        .retry_enabled_i,.next_rx_seq_i,.implicit_pds_i(retrain_start),
        .flit_valid_o(rx_flit_valid),.flit_ready_i(rx_flit_ready),.flit_o(rx_flit),
        .pds_seen_o,.stream_pos_mod256_o(),.framing_error_o
    );
    assign rdi_rx_ready_o=rx_enable && rx_byte_ready;

    ucie_rx_flit_checker u_rx_check (
        .clk_i,.rst_ni,.flit_valid_i(rx_flit_valid),.flit_ready_o(rx_flit_ready),
        .flit_i(rx_flit),.payload_valid_o(rx_payload_valid),
        .payload_ready_i(rx_payload_ready),.header_o(rx_header),
        .payload_o(rx_payload),.crc_error_o(rx_crc_error_o)
    );
    // Preserve a completed payload/control flit while the RDI/FDI bridge is
    // not in Active; do not silently drain it while the FDI valid is gated.
    assign rx_payload_ready=rx_enable &&
                            ((rx_header[7:6]!=2'b01) || fdi_rx_ready_i);
    assign fdi_rx_valid_o=rx_payload_valid && (rx_header[7:6]==2'b01) && rx_enable;
    assign fdi_rx_payload_o=rx_payload;
    assign retrain_req_o=retry_retrain_req || state_error;
endmodule
