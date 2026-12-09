module ucie_uvm_tb;
  bit clk=0;
  always #5 clk=~clk;
  ucie_flit_if vif(clk);

  assign vif.rdi_tx_ready=vif.rdi_rx_ready;
  assign vif.rdi_rx_valid=vif.rdi_tx_valid;
  assign vif.rdi_rx_data=vif.rdi_tx_data;

  ucie_fdi_rdi_adapter #(.REPLAY_DEPTH(8)) dut (
    .clk_i(clk),.rst_ni(vif.rst_n),
    .fdi_lp_state_req_i(vif.fdi_lp_state_req),.fdi_lp_linkerror_i(vif.fdi_lp_linkerror),
    .rdi_pl_state_sts_i(vif.rdi_pl_state_sts),.rdi_pl_inband_pres_i(vif.rdi_pl_inband_pres),
    .adapter_linkerror_i(vif.adapter_linkerror),.adapter_params_done_i(vif.adapter_params_done),
    .rdi_lp_state_req_o(vif.rdi_lp_state_req),.rdi_lp_linkerror_o(vif.rdi_lp_linkerror),
    .fdi_pl_state_sts_o(vif.fdi_pl_state_sts),.fdi_pl_inband_pres_o(vif.fdi_pl_inband_pres),
    .fdi_tx_valid_i(vif.fdi_tx_valid),.fdi_tx_ready_o(vif.fdi_tx_ready),
    .fdi_tx_payload_i(vif.fdi_tx_payload),.fdi_tx_stack_i(vif.fdi_tx_stack),
    .fdi_tx_mode_i(vif.fdi_tx_mode),
    .pds_req_i(vif.pds_req),.pds_ready_o(vif.pds_ready),
    .retry_header_valid_i(vif.retry_header_valid),.retry_header_ready_o(vif.retry_header_ready),
    .retry_header_i(vif.retry_header),.retry_protocol_error_o(vif.retry_protocol_error),
    .flit_time_tick_i(vif.flit_time_tick),.seq_handshake_active_i(vif.seq_handshake_active),
    .seq_handshake_exit_i(vif.seq_handshake_exit),.retry_timeout_o(vif.retry_timeout),
    .retrain_req_o(vif.retrain_req),
    .rdi_tx_ready_i(vif.rdi_tx_ready),.rdi_tx_valid_o(vif.rdi_tx_valid),
    .rdi_tx_data_o(vif.rdi_tx_data),.rdi_tx_stream_pos_o(vif.rdi_tx_stream_pos),
    .rdi_rx_valid_i(vif.rdi_rx_valid),.rdi_rx_ready_o(vif.rdi_rx_ready),
    .rdi_rx_data_i(vif.rdi_rx_data),.retry_enabled_i(vif.retry_enabled),
    .next_rx_seq_i(vif.next_rx_seq),
    .fdi_rx_valid_o(vif.fdi_rx_valid),.fdi_rx_ready_i(vif.fdi_rx_ready),
    .fdi_rx_payload_o(vif.fdi_rx_payload),.rx_crc_error_o(vif.rx_crc_error),
    .pds_seen_o(vif.pds_seen),.framing_error_o(vif.framing_error),
    .format_error_o(vif.format_error),.tx_replay_overflow_o(vif.tx_replay_overflow),
    .tx_sequence_debug_o(vif.tx_sequence_debug)
  );

  ucie_sideband_packet_tx #(.INITIAL_CREDITS(8)) sb_tx (
    .clk_i(clk),.rst_ni(vif.rst_n),
    .request_valid_i(vif.sb_request_valid),.request_ready_o(vif.sb_request_ready),
    .request_header_i(vif.sb_request_header),.request_data_i(vif.sb_request_data),
    .request_data_present_i(vif.sb_data_present),.request_data_32bit_i(vif.sb_data_32bit),
    .cfg_valid_o(vif.sb_cfg_valid),.cfg_ready_i(vif.sb_cfg_ready),
    .cfg_data_o(vif.sb_cfg_data),.cfg_last_o(vif.sb_cfg_last),
    .packet_done_o(vif.sb_packet_done),.credit_return_i(vif.sb_rx_credit_return),
    .credits_available_o(vif.sb_credits),.credit_error_o(vif.sb_credit_error),
    .opcode_error_o(vif.sb_opcode_error)
  );
  ucie_sideband_packet_rx sb_rx (
    .clk_i(clk),.rst_ni(vif.rst_n),
    .cfg_valid_i(vif.sb_cfg_valid),.cfg_ready_o(vif.sb_cfg_ready),.cfg_data_i(vif.sb_cfg_data),
    .packet_valid_o(vif.sb_rx_packet_valid),.packet_ready_i(vif.sb_rx_packet_ready),
    .packet_header_o(vif.sb_rx_header),.packet_data_o(vif.sb_rx_data),
    .packet_has_data_o(vif.sb_rx_has_data),.packet_data_32bit_o(vif.sb_rx_data32),
    .packet_parity_error_o(vif.sb_rx_parity_error),.packet_opcode_error_o(vif.sb_rx_opcode_error),
    .rx_credit_return_o(vif.sb_rx_credit_return)
  );

  initial begin
    vif.rst_n=0;
    vif.fdi_lp_state_req=4'h1; vif.fdi_lp_linkerror=0;
    vif.rdi_pl_state_sts=4'h1; vif.rdi_pl_inband_pres=1;
    vif.adapter_linkerror=0; vif.adapter_params_done=1;
    vif.fdi_tx_valid=0; vif.fdi_tx_payload='0; vif.fdi_tx_stack=0; vif.fdi_tx_mode=0;
    vif.pds_req=0; vif.retry_header_valid=0; vif.retry_header=0;
    vif.flit_time_tick=0; vif.seq_handshake_active=0; vif.seq_handshake_exit=0;
    vif.retry_enabled=1; vif.next_rx_seq=1; vif.fdi_rx_ready=1;
    vif.sb_request_valid=0; vif.sb_request_header=0; vif.sb_request_data=0;
    vif.sb_data_present=0; vif.sb_data_32bit=0; vif.sb_rx_packet_ready=1;
    repeat(5) @(posedge clk);
    vif.rst_n=1;
    uvm_config_db#(virtual ucie_flit_if)::set(null,"*","vif",vif);
    run_test("ucie_adapter_test");
  end
endmodule
