`timescale 1ns/1ps
module tb_tx_adapter_top;
  logic clk_i=0,rst_ni=0;
  logic stream_valid_i=0,stream_ready_o; logic [1:0] header_mode_i=0;
  logic stack_id_i=0; logic [7:0] seq_num_i=1; logic [511:0] payload_i=0;
  logic retry_header_valid_i=0,retry_header_ready_o; logic [15:0] retry_header_i=0;
  logic retry_protocol_error_o,phy_tx_valid_o,phy_tx_ready_i=1;
  logic [543:0] phy_tx_flit_o; logic [3:0] replay_occupancy_o;
  logic replay_active_o,format_error_o,replay_overflow_o,bad_ack_o,bad_nak_o;
  always #5 clk_i=~clk_i;
  ucie_tx_adapter_top #(.REPLAY_DEPTH(8)) dut(.*);
  task automatic tick; @(posedge clk_i); #1; endtask
  initial begin
    for(int i=0;i<64;i++) payload_i[i*8+:8]=i[7:0];
    repeat(2) tick(); rst_ni=1; #1;
    if(!stream_ready_o || format_error_o) $fatal(1,"TX top not ready for DATA");
    stream_valid_i=1; tick(); stream_valid_i=0; tick();
    if(!phy_tx_valid_o || phy_tx_flit_o!=={16'hE721,payload_i,16'h0140}) $fatal(1,"TX top data/CRC/flit mismatch");
    if(replay_occupancy_o!=1) $fatal(1,"replay FIFO enqueue failed");
    tick(); if(phy_tx_valid_o || replay_occupancy_o!=1) $fatal(1,"transmitted flit should remain pending ACK");
    retry_header_i=16'h1100; retry_header_valid_i=1;
    if(!retry_header_ready_o) $fatal(1,"ACK input should be ready");
    tick(); retry_header_valid_i=0;
    if(replay_occupancy_o!=0 || retry_protocol_error_o || bad_ack_o) $fatal(1,"ACK did not clear replay entry");
    seq_num_i=0; stream_valid_i=1; #1;
    if(stream_ready_o || !format_error_o) $fatal(1,"zero sequence should be rejected");
    stream_valid_i=0;
    $display("PASS: integrated DATA header, CRC, formatter, replay enqueue and ACK retirement"); $finish;
  end
endmodule
