`timescale 1ns/1ps
module tb_retry_timeout_ctrl;
  logic clk_i=0,rst_ni=0,link_active_i=0,flit_time_tick_i=0,flit_tx_fire_i=0;
  logic ack_or_nak_fire_i=0,timeout_replay_accept_i=0,outstanding_valid_i=1;
  logic [7:0] oldest_unacked_seq_i=8'hFF; logic replay_busy_i=0;
  logic seq_handshake_active_i=0,seq_handshake_exit_i=0;
  logic timeout_replay_valid_o; logic [7:0] timeout_replay_seq_o;
  logic [8:0] replay_timeout_count_o; logic [7:0] seq_handshake_flit_count_o;
  logic retrain_req_o,timeout_saturated_o;
  logic seq_alloc=0; logic [7:0] sequence_o;
  always #5 clk_i=~clk_i;
  ucie_retry_timeout_ctrl #(.REPLAY_TIMEOUT_LIMIT(3),.SEQ_HANDSHAKE_LIMIT(4)) dut(.*);
  ucie_seq_counter u_seq(.clk_i,.rst_ni,.allocate_i(seq_alloc),.sequence_o);
  task automatic tick; @(posedge clk_i); #1; endtask
  initial begin
    repeat(2) tick(); rst_ni=1; link_active_i=1;
    repeat(3) begin flit_time_tick_i=1; tick(); end
    flit_time_tick_i=0;
    if(!timeout_replay_valid_o || timeout_replay_seq_o!=8'hFF || replay_timeout_count_o!=3)
      $fatal(1,"timeout did not request replay from oldest sequence");
    repeat(2) tick();
    if(!timeout_replay_valid_o || timeout_replay_seq_o!=8'hFF) $fatal(1,"timeout request was not held under backpressure");
    timeout_replay_accept_i=1; tick(); timeout_replay_accept_i=0;
    if(timeout_replay_valid_o) $fatal(1,"timeout request did not clear on acceptance");
    if(replay_timeout_count_o!=0) $fatal(1,"timeout counter did not restart after replay acceptance");
    seq_handshake_active_i=1;
    repeat(4) begin flit_tx_fire_i=1; tick(); end
    flit_tx_fire_i=0; seq_handshake_active_i=0;
    if(!retrain_req_o) $fatal(1,"128-flit handshake threshold trigger missing");
    // Allocator reserves sequence 0 and wraps 255 -> 1.
    repeat(254) begin seq_alloc=1; tick(); end
    seq_alloc=0;
    if(sequence_o!=8'hFF) $fatal(1,"sequence allocator did not reach FF");
    seq_alloc=1; tick(); seq_alloc=0;
    if(sequence_o!=8'h01) $fatal(1,"sequence allocator did not wrap to 1");
    $display("PASS: sticky replay timeout, handshake retrain and 255-to-1 sequence wrap"); $finish;
  end
endmodule
