`timescale 1ns/1ps
module tb_fdi_rdi_adapter;
  logic clk_i=0,rst_ni=0;
  logic [3:0] fdi_lp_state_req_i=4'h1; logic fdi_lp_linkerror_i=0;
  logic [3:0] rdi_pl_state_sts_i=4'h1; logic rdi_pl_inband_pres_i=1,adapter_linkerror_i=0,adapter_params_done_i=1;
  logic [3:0] rdi_lp_state_req_o,fdi_pl_state_sts_o;
  logic rdi_lp_linkerror_o,fdi_pl_inband_pres_o;
  logic fdi_tx_valid_i=0,fdi_tx_ready_o; logic [511:0] fdi_tx_payload_i=0;
  logic fdi_tx_stack_i=0; logic [1:0] fdi_tx_mode_i=0;
  logic pds_req_i=0,pds_ready_o,retry_header_valid_i=0,retry_header_ready_o;
  logic [15:0] retry_header_i=0; logic retry_protocol_error_o;
  logic flit_time_tick_i=0,seq_handshake_active_i=0,seq_handshake_exit_i=0;
  logic retry_timeout_o,retrain_req_o;
  logic rdi_tx_ready_i,rdi_tx_valid_o; logic [7:0] rdi_tx_data_o,rdi_tx_stream_pos_o;
  logic rdi_rx_valid_i,rdi_rx_ready_o; logic [7:0] rdi_rx_data_i;
  logic retry_enabled_i=1; logic [7:0] next_rx_seq_i=1;
  logic fdi_rx_valid_o,fdi_rx_ready_i=1; logic [511:0] fdi_rx_payload_o;
  logic rx_crc_error_o,pds_seen_o,framing_error_o,format_error_o,tx_replay_overflow_o;
  logic [7:0] tx_sequence_debug_o;
  integer pds_count=0, stream_bytes=0;
  always #5 clk_i=~clk_i;
  assign rdi_tx_ready_i=rdi_rx_ready_o;
  assign rdi_rx_valid_i=rdi_tx_valid_o;
  assign rdi_rx_data_i=rdi_tx_data_o;
  always @(posedge clk_i) if(rdi_tx_valid_o && rdi_tx_ready_i) stream_bytes++;
  always @(negedge clk_i) if(pds_seen_o) pds_count++;

  ucie_fdi_rdi_adapter #(.REPLAY_DEPTH(8)) dut(.*);
  task automatic tick; @(posedge clk_i); #1; endtask
  task automatic send_payload(input logic [511:0] p);
    @(negedge clk_i); fdi_tx_payload_i=p; fdi_tx_valid_i=1;
    do @(posedge clk_i); while(!fdi_tx_ready_o);
    @(negedge clk_i); fdi_tx_valid_i=0;
  endtask
  task automatic check_payload(input logic [511:0] expected);
    wait(fdi_rx_valid_o); #1;
    if(fdi_rx_payload_o!==expected) $fatal(1,"FDI/RDI loopback payload mismatch");
    if(rx_crc_error_o || framing_error_o) $fatal(1,"unexpected RX CRC/framing error");
    tick();
  endtask
  initial begin
    logic [511:0] p0,p1;
    for(int i=0;i<64;i++) begin p0[i*8+:8]=8'(i); p1[i*8+:8]=8'(255-i); end
    repeat(2) tick(); rst_ni=1; repeat(2) tick();
    if(!fdi_tx_ready_o || fdi_pl_state_sts_o!=4'h1) $fatal(1,"FDI/RDI Active state not propagated");
    send_payload(p0); check_payload(p0);
    send_payload(p1); check_payload(p1);
    if(rdi_tx_stream_pos_o!=8'd136) $fatal(1,"two consecutive 68B flits should advance stream position by 136");
    if(tx_sequence_debug_o!=3) $fatal(1,"internal TX sequence allocator did not advance to 3");
    next_rx_seq_i=3;
    @(negedge clk_i); pds_req_i=1;
    do @(posedge clk_i); while(!pds_ready_o);
    @(negedge clk_i); pds_req_i=0;
    wait(pds_count==1);
    wait(rdi_tx_stream_pos_o==8'd0); #1;
    if(fdi_rx_valid_o || rx_crc_error_o || framing_error_o)
      $fatal(1,"PDS token/fill must not be forwarded as Protocol Layer payload");
    if(retrain_req_o || retry_timeout_o || tx_replay_overflow_o || format_error_o)
      $fatal(1,"unexpected error/retrain/overflow");
    $display("PASS: FDI/RDI Active state, internal sequence, continuous flits, CRC loopback and PDS drain");
    $finish;
  end
endmodule
