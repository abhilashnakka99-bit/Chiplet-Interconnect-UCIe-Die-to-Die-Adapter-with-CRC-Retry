`timescale 1ns/1ps
module tb_ucie_flit_formatter;
 logic clk_i,rst_ni,valid_i,ready_o,pds_i,valid_o,ready_i,stack_id_i;
 logic [511:0] payload_i; logic [1:0] protocol_id_i,ack_nak_i;
 logic [7:0] seq_num_i; logic [15:0] crc_i; logic [543:0] flit_o,expected_flit;
 ucie_flit_formatter dut (.*);
 initial begin clk_i=0; forever #5 clk_i=~clk_i; end
 task automatic tick; @(posedge clk_i); #1; endtask
 task automatic check(input logic [543:0] exp,input string label);
  if(valid_o!==1) $fatal(1,"%s: valid_o low",label);
  if(flit_o!==exp) begin $display("expected=%h actual=%h",exp,flit_o); $fatal(1,"%s mismatch",label); end
 endtask
 initial begin
  rst_ni=0; valid_i=0; ready_i=0; payload_i='0; protocol_id_i='0;
  stack_id_i=0; pds_i=0; ack_nak_i='0; seq_num_i='0; crc_i='0;
  repeat(2) tick(); rst_ni=1; #1;
  if(valid_o!==0 || ready_o!==1) $fatal(1,"reset/empty failed");
  for(int i=0;i<64;i++) payload_i[i*8+:8]=8'hA0+i;
  protocol_id_i=2'b01; stack_id_i=1; pds_i=0; ack_nak_i=2'b01; seq_num_i=8'h3D; crc_i=16'hBEEF;
  expected_flit={16'hBEEF,payload_i,8'h1D,8'h63}; valid_i=1; tick(); valid_i=0;
  check(expected_flit,"regular header");
  payload_i='0; protocol_id_i='0; stack_id_i=0; ack_nak_i='0; seq_num_i='0; crc_i='0;
  repeat(3) begin tick(); check(expected_flit,"backpressure stability"); if(ready_o!==0) $fatal(1,"ready_o high while stalled"); end
  ready_i=1; tick(); if(valid_o!==0) $fatal(1,"consume failed");
  for(int j=0;j<64;j++) payload_i[j*8+:8]=8'h20+j;
  protocol_id_i=0; stack_id_i=0; pds_i=1; ack_nak_i=0; seq_num_i=8'hA5; crc_i=16'h1234;
  expected_flit={16'h1234,payload_i,8'hC5,8'h1A}; valid_i=1; tick(); check(expected_flit,"PDS header");
  for(int k=0;k<64;k++) payload_i[k*8+:8]=8'h50+k;
  protocol_id_i=2'b01; stack_id_i=0; pds_i=0; ack_nak_i=2'b10; seq_num_i=8'h72; crc_i=16'hCAFE;
  expected_flit={16'hCAFE,payload_i,8'h22,8'h47}; ready_i=1; valid_i=1; tick(); check(expected_flit,"consume/refill");
  valid_i=0; tick(); if(valid_o!==0) $fatal(1,"final consume failed");
  $display("PASS: ucie_flit_formatter directed tests completed."); $finish;
 end
endmodule
