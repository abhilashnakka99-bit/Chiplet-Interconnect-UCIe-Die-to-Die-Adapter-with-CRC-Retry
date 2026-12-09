`timescale 1ns/1ps
module tb_sideband_packet;
  logic clk_i=0,rst_ni=0;
  logic request_valid_i=0,request_ready_o; logic [63:0] request_header_i=0,request_data_i=0;
  logic request_data_present_i=0,request_data_32bit_i=0;
  logic cfg_valid_o,cfg_ready_i; logic [31:0] cfg_data_o; logic cfg_last_o,packet_done_o;
  logic credit_return_i=0; logic [5:0] credits_available_o; logic credit_error_o,opcode_error_o;
  logic rx_cfg_ready; logic packet_valid,packet_ready=0; logic [63:0] packet_header,packet_data;
  logic packet_has_data,packet_data32,packet_parity_error,packet_opcode_error,rx_credit_return;
  always #5 clk_i=~clk_i;
  ucie_sideband_packet_tx #(.INITIAL_CREDITS(2)) tx(
    .clk_i,.rst_ni,.request_valid_i,.request_ready_o,.request_header_i,.request_data_i,
    .request_data_present_i,.request_data_32bit_i,.cfg_valid_o,.cfg_ready_i(rx_cfg_ready),
    .cfg_data_o,.cfg_last_o,.packet_done_o,.credit_return_i(rx_credit_return),
    .credits_available_o,.credit_error_o,.opcode_error_o);
  ucie_sideband_packet_rx rx(
    .clk_i,.rst_ni,.cfg_valid_i(cfg_valid_o),.cfg_ready_o(rx_cfg_ready),.cfg_data_i(cfg_data_o),
    .packet_valid_o(packet_valid),.packet_ready_i(packet_ready),.packet_header_o(packet_header),
    .packet_data_o(packet_data),.packet_has_data_o(packet_has_data),
    .packet_data_32bit_o(packet_data32),.packet_parity_error_o(packet_parity_error),
    .packet_opcode_error_o(packet_opcode_error),.rx_credit_return_o(rx_credit_return));
  task automatic tick; @(posedge clk_i); #1; endtask
  task automatic send_packet(input logic [63:0] h,input logic [63:0] d,input logic has_data,input logic data32);
    @(negedge clk_i); request_header_i=h; request_data_i=d;
    request_data_present_i=has_data; request_data_32bit_i=data32; request_valid_i=1;
    do @(posedge clk_i); while(!request_ready_o);
    @(negedge clk_i); request_valid_i=0;
  endtask
  initial begin
    repeat(2) tick(); rst_ni=1;
    // 01001: 64-bit memory write, one local sideband credit consumed.
    send_packet(64'h1122334455667789,64'h0123456789ABCDEF,1'b1,1'b0);
    wait(packet_valid); #1;
    if(!packet_has_data || packet_data32 || packet_header[61:0]!==request_header_i[61:0] ||
       packet_data!==64'h0123456789ABCDEF || packet_parity_error || packet_opcode_error)
      $fatal(1,"sideband 64b write framing/parity mismatch");
    if(credits_available_o!=1 || credit_error_o || opcode_error_o) $fatal(1,"local credit accounting");
    packet_ready=1; tick(); packet_ready=0;
    if(credits_available_o!=2) $fatal(1,"local credit return did not restore credit");

    // 10000: completion is not limited by or charged against the local credit pool.
    send_packet(64'hFEDCBA9876543210,64'hAABBCCDDEEFF0011,1'b0,1'b0);
    wait(packet_valid); #1;
    if(packet_has_data || packet_data32 || packet_parity_error || packet_opcode_error ||
       packet_header[61:0]!==request_header_i[61:0])
      $fatal(1,"completion framing/parity mismatch");
    if(credits_available_o!=2) $fatal(1,"completion incorrectly consumed a local credit");
    packet_ready=1; tick(); packet_ready=0;
    if(credits_available_o!=2) $fatal(1,"completion incorrectly returned a local credit");

    // 00001: 32-bit memory write, upper data half is zero-padded.
    send_packet(64'h0F0E0D0C0B0A0901,64'hFFFFFFFFCAFEBABE,1'b1,1'b1);
    wait(packet_valid); #1;
    if(!packet_data32 || packet_data!==64'h00000000CAFEBABE ||
       packet_parity_error || packet_opcode_error)
      $fatal(1,"32-bit write zero padding or parity mismatch");
    packet_ready=1; tick(); packet_ready=0;
    if(credit_error_o) $fatal(1,"unexpected sideband credit error");
    $display("PASS: sideband opcodes, 32/64-bit framing, CP/DP parity and local credits"); $finish;
  end
endmodule
