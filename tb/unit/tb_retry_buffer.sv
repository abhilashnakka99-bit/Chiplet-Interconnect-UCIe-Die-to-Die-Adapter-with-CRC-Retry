`timescale 1ns/1ps
module tb_retry_buffer;
  logic clk_i=0,rst_ni=0;
  logic [1:0] mode_i=0; logic stack_id_i=0; logic [7:0] seq_i=1;
  logic [15:0] hdr; logic hdr_valid;
  logic [15:0] retry_hdr; logic retry_valid=0;
  logic ack_valid,nak_valid,proto_err; logic [7:0] ack_seq,nak_seq;
  logic enq_valid=0,enq_ready; logic [543:0] enq_flit;
  logic ctrl_ready,tx_valid,tx_ready=0; logic [543:0] tx_flit;
  logic [3:0] occupancy; logic replay_active,replay_start,overflow,bad_ack,bad_nak;
  logic oldest_valid; logic [7:0] oldest_seq;
  always #5 clk_i=~clk_i;
  ucie_flit_header_encoder u_enc(.mode_i,.stack_id_i,.seq_num_i(seq_i),.header_o(hdr),.header_valid_o(hdr_valid));
  ucie_ack_nak_decoder u_dec(.header_i(retry_hdr),.ack_valid_o(ack_valid),.ack_seq_o(ack_seq),.nak_valid_o(nak_valid),.nak_seq_o(nak_seq),.protocol_error_o(proto_err));
  ucie_tx_replay_buffer #(.DEPTH(8)) dut(
    .clk_i,.rst_ni,.enqueue_valid_i(enq_valid),.enqueue_ready_o(enq_ready),.enqueue_flit_i(enq_flit),
    .ack_valid_i(retry_valid && ack_valid),.ack_seq_i(ack_seq),
    .nak_valid_i(retry_valid && nak_valid),.nak_seq_i(nak_seq),
    .timeout_nak_valid_i(1'b0),.timeout_nak_seq_i(8'h00),
    .retry_ctrl_ready_o(ctrl_ready),.tx_valid_o(tx_valid),.tx_ready_i(tx_ready),.tx_flit_o(tx_flit),
    .occupancy_o(occupancy),.replay_active_o(replay_active),.replay_start_o(replay_start),
    .oldest_unacked_valid_o(oldest_valid),.oldest_unacked_seq_o(oldest_seq),
    .overflow_o(overflow),.bad_ack_o(bad_ack),.bad_nak_o(bad_nak));
  function automatic logic [543:0] make_flit(input logic [7:0] seq);
    logic [15:0] h;
    h={2'b00,2'b00,seq[3:0],2'b00,1'b0,1'b0,seq[7:4]};
    return {16'h0000,512'h0,h};
  endfunction
  function automatic logic [7:0] get_seq(input logic [543:0] f);
    return {f[3:0],f[11:8]};
  endfunction
  task automatic tick; @(posedge clk_i); #1; endtask
  task automatic enqueue_seq(input logic [7:0] s);
    enq_valid=1; enq_flit=make_flit(s); tick(); enq_valid=0;
  endtask
  initial begin
    retry_hdr='0; enq_flit='0;
    repeat(2) tick(); rst_ni=1; #1;
    enqueue_seq(1); enqueue_seq(2); enqueue_seq(3);
    if(occupancy!=3 || !tx_valid || get_seq(tx_flit)!=1) $fatal(1,"queue fill/head order");
    tx_ready=1; tick();
    if(!tx_valid || get_seq(tx_flit)!=2) $fatal(1,"sequence 2 missing");
    tick();
    if(!tx_valid || get_seq(tx_flit)!=3) $fatal(1,"sequence 3 missing");
    if(!oldest_valid || oldest_seq!=1) $fatal(1,"oldest outstanding sequence mismatch");

    retry_hdr=16'h2100; retry_valid=1; #1;
    if(!nak_valid || nak_seq!=2 || proto_err || !ctrl_ready) $fatal(1,"NAK decode/ready");
    tick(); retry_valid=0;
    if(!replay_active || !replay_start || !tx_valid || get_seq(tx_flit)!=2) $fatal(1,"replay start");
    tx_ready=0;
    repeat(2) begin tick(); if(!tx_valid || get_seq(tx_flit)!=2 || ctrl_ready) $fatal(1,"stalled replay changed"); end
    tx_ready=1; tick();
    if(!tx_valid || get_seq(tx_flit)!=3) $fatal(1,"replay beat 3 missing");
    tick();
    if(replay_active || tx_valid) $fatal(1,"replay completion");

    retry_hdr=16'h1300; retry_valid=1; #1;
    if(!ack_valid || ack_seq!=3) $fatal(1,"ACK decode");
    tick(); retry_valid=0;
    if(occupancy!=0 || bad_ack || bad_nak || oldest_valid) $fatal(1,"cumulative ACK retirement");

    // 255 -> 1 sequence wrap (sequence zero is deliberately skipped).
    enqueue_seq(8'hFE); enqueue_seq(8'hFF); enqueue_seq(8'h01); enqueue_seq(8'h02);
    tx_ready=1;
    repeat(4) tick();
    if(!oldest_valid || oldest_seq!=8'hFE) $fatal(1,"wrapped oldest sequence");
    retry_hdr=16'h1100; retry_valid=1; #1;
    if(!ack_valid || ack_seq!=1 || !ctrl_ready) $fatal(1,"wrapped ACK decode");
    tick(); retry_valid=0;
    if(occupancy!=1 || !oldest_valid || oldest_seq!=8'h02)
      $fatal(1,"cumulative ACK across sequence wrap");
    $display("PASS: queue ordering, NAK replay, backpressure, cumulative ACK and sequence wrap"); $finish;
  end
endmodule
