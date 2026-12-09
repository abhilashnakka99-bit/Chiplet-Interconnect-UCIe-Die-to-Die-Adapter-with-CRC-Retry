`timescale 1ns/1ps
module tb_flit_crc;
  logic clk_i=0, rst_ni=0;
  logic [1:0] mode_i=0;
  logic stack_id_i=0;
  logic [7:0] seq_num_i=8'h01;
  logic [15:0] header;
  logic header_valid;
  logic [511:0] payload;
  logic [527:0] crc_message;
  logic [15:0] crc;
  logic valid_i=0, ready_o, valid_o, ready_i=0;
  logic [543:0] flit;
  logic [15:0] crc_expected;
  logic crc_ok;
  logic [543:0] corrupt_flit;
  logic rx_valid=0, rx_ready, payload_valid, payload_ready=1, crc_error;
  logic [15:0] rx_header;
  logic [511:0] rx_payload;

  always #5 clk_i=~clk_i;
  ucie_flit_header_encoder u_hdr(.mode_i,.stack_id_i,.seq_num_i,.header_o(header),.header_valid_o(header_valid));
  assign crc_message={payload,header};
  ucie_crc16_gen u_crc(.message_i(crc_message),.crc_o(crc));
  ucie_flit_formatter u_fmt(.clk_i,.rst_ni,.valid_i,.ready_o,.header_i(header),.payload_i(payload),.crc_i(crc),.valid_o,.ready_i,.flit_o(flit));
  ucie_crc16_check u_check(.flit_i(corrupt_flit),.crc_expected_o(crc_expected),.crc_ok_o(crc_ok));
  ucie_rx_flit_checker u_rx(.clk_i,.rst_ni,.flit_valid_i(rx_valid),.flit_ready_o(rx_ready),.flit_i(corrupt_flit),.payload_valid_o(payload_valid),.payload_ready_i(payload_ready),.header_o(rx_header),.payload_o(rx_payload),.crc_error_o(crc_error));

  task automatic tick; @(posedge clk_i); #1; endtask
  initial begin
    payload='0;
    for(int i=0;i<64;i++) payload[i*8+:8]=i[7:0];
    repeat(2) tick(); rst_ni=1; #1;
    if(!header_valid || header!==16'h0140) $fatal(1,"Format 2 DATA header mismatch: %h",header);
    if(crc!==16'hE721) $fatal(1,"CRC reference vector mismatch: %h",crc);
    valid_i=1; tick(); valid_i=0;
    if(!valid_o || flit!=={16'hE721,payload,16'h0140}) $fatal(1,"68B formatter output mismatch");
    corrupt_flit=flit; #1;
    if(!crc_ok || crc_expected!==16'hE721) $fatal(1,"good CRC rejected");
    rx_valid=1; tick(); rx_valid=0;
    if(!payload_valid || rx_header!==header || rx_payload!==payload || crc_error) $fatal(1,"RX valid-flit path failed");
    corrupt_flit=flit ^ (544'b1<<40); #1;
    if(crc_ok) $fatal(1,"single-bit corruption was not detected");
    rx_valid=1; tick(); rx_valid=0;
    if(!crc_error || payload_valid) $fatal(1,"RX forwarded corrupted flit or missed CRC error");
    repeat(2) begin tick(); if(!valid_o || flit!=={16'hE721,payload,16'h0140}) $fatal(1,"formatter changed under backpressure"); end
    ready_i=1; tick(); if(valid_o) $fatal(1,"formatter failed to consume output");
    $display("PASS: header, 68B formatter, CRC generator/checker and RX CRC gating"); $finish;
  end
endmodule
