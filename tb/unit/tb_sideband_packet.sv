`timescale 1ns/1ps
module tb_sideband_packet;
  logic clk_i=0,rst_ni=0;
  logic request_valid_i=0,request_ready_o;
  logic [63:0] request_header_i=0,request_data_i=0;
  logic request_data_present_i=0,request_data_32bit_i=0;
  logic cfg_valid_o,cfg_ready_i; logic [31:0] cfg_data_o;
  logic cfg_last_o,packet_done_o,credit_return_i=0;
  logic [5:0] credits_available_o; logic credit_error_o,opcode_error_o;
  logic rx_cfg_ready,packet_valid,packet_ready=0;
  logic [63:0] packet_header,packet_data;
  logic packet_has_data,packet_data32,packet_parity_error,packet_opcode_error,rx_credit_return;

  always #5 clk_i=~clk_i;
  ucie_sideband_packet_tx #(.INITIAL_CREDITS(2)) tx(
    .clk_i,.rst_ni,.request_valid_i,.request_ready_o,.request_header_i,.request_data_i,
    .request_data_present_i,.request_data_32bit_i,.cfg_valid_o,.cfg_ready_i(rx_cfg_ready),
    .cfg_data_o,.cfg_last_o,.packet_done_o,.credit_return_i(rx_credit_return),
    .credits_available_o,.credit_error_o,.opcode_error_o
  );
  ucie_sideband_packet_rx rx(
    .clk_i,.rst_ni,.cfg_valid_i(cfg_valid_o),.cfg_ready_o(rx_cfg_ready),.cfg_data_i(cfg_data_o),
    .packet_valid_o(packet_valid),.packet_ready_i(packet_ready),.packet_header_o(packet_header),
    .packet_data_o(packet_data),.packet_has_data_o(packet_has_data),
    .packet_data_32bit_o(packet_data32),.packet_parity_error_o(packet_parity_error),
    .packet_opcode_error_o(packet_opcode_error),.rx_credit_return_o(rx_credit_return)
  );

  task automatic tick;
    @(posedge clk_i); #1;
  endtask

  task automatic send_packet(
    input logic [63:0] h, input logic [63:0] d,
    input logic has_data, input logic data32
  );
    @(negedge clk_i);
    request_header_i=h; request_data_i=d;
    request_data_present_i=has_data; request_data_32bit_i=data32;
    request_valid_i=1;
    do @(posedge clk_i); while(!request_ready_o);
    @(negedge clk_i); request_valid_i=0;
  endtask

  task automatic check_opcode(
    input logic [4:0] opcode,
    input logic has_data,
    input logic data32,
    input logic [63:0] data
  );
    logic [63:0] h, expected_data;
    begin
      h=64'hA5C35A96_12345670;
      h[4:0]=opcode;
      send_packet(h,data,has_data,data32);
      wait(packet_valid); #1;
      expected_data = !has_data ? 64'b0 :
                      (data32 ? {32'b0,data[31:0]} : data);
      if(packet_header[61:0] !== h[61:0])
        $fatal(1,"opcode %05b header corruption: expected=%h actual=%h",opcode,h,packet_header);
      if(packet_has_data !== has_data || packet_data32 !== data32)
        $fatal(1,"opcode %05b payload shape mismatch: has=%b width32=%b",opcode,packet_has_data,packet_data32);
      if(packet_data !== expected_data)
        $fatal(1,"opcode %05b data mismatch: expected=%h actual=%h",opcode,expected_data,packet_data);
      if(packet_parity_error || packet_opcode_error)
        $fatal(1,"opcode %05b parity/opcode error",opcode);
      if(credit_error_o || opcode_error_o)
        $fatal(1,"opcode %05b unexpected TX credit/opcode error",opcode);

      packet_ready=1; tick(); packet_ready=0;
      // Requests/messages consume a local credit which returns on packet
      // consumption; completions bypass both consume and return.
      if(credits_available_o!=2)
        $fatal(1,"opcode %05b local credit count did not recover: %0d",opcode,credits_available_o);
    end
  endtask

  initial begin
    repeat(2) tick(); rst_ni=1;

    // Memory and configuration requests: 32- and 64-bit phases.
    check_opcode(5'b00000,1'b0,1'b0,64'h0123456789ABCDEF); // 32b MemRd
    check_opcode(5'b00001,1'b1,1'b1,64'hFFFFFFFFCAFEBABE); // 32b MemWr
    check_opcode(5'b00100,1'b0,1'b0,64'h0123456789ABCDEF); // 32b CfgRd
    check_opcode(5'b00101,1'b1,1'b1,64'hFFFFFFFF89ABCDEF); // 32b CfgWr
    check_opcode(5'b01000,1'b0,1'b0,64'h0123456789ABCDEF); // 64b MemRd
    check_opcode(5'b01001,1'b1,1'b0,64'h0123456789ABCDEF); // 64b MemWr
    check_opcode(5'b01100,1'b0,1'b0,64'h0123456789ABCDEF); // 64b CfgRd
    check_opcode(5'b01101,1'b1,1'b0,64'hFEDCBA9876543210); // 64b CfgWr

    // Completion opcodes bypass local request credits.
    check_opcode(5'b10000,1'b0,1'b0,64'h0);
    check_opcode(5'b10001,1'b1,1'b1,64'hFFFFFFFF11223344);
    check_opcode(5'b11001,1'b1,1'b0,64'h1122334455667788);

    // Messages are charged to the local credit pool.
    check_opcode(5'b10010,1'b0,1'b0,64'h0);
    check_opcode(5'b11011,1'b1,1'b0,64'h8877665544332211);

    // Reserved opcode must be rejected before any header phase is emitted.
    @(negedge clk_i);
    request_header_i=64'h123456789ABCDEF2;
    request_header_i[4:0]=5'b00010;
    request_valid_i=1;
    #1;
    if(!opcode_error_o || request_ready_o || cfg_valid_o)
      $fatal(1,"reserved sideband opcode was not rejected");
    @(negedge clk_i); request_valid_i=0;
    if(credits_available_o!=2 || credit_error_o)
      $fatal(1,"reserved opcode changed local credit state");

    $display("PASS: all 13 legal sideband opcodes, CP/DP parity, 32/64-bit framing, reserved opcode rejection and local credits");
    $finish;
  end
endmodule
