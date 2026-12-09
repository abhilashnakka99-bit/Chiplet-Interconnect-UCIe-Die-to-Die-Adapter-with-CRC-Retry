`timescale 1ns/1ps
module tb_pds_stream_tx;
  logic clk_i=0,rst_ni=0;
  logic flit_valid_i=0,flit_ready_o; logic [543:0] flit_i='0;
  logic pds_req_i=0,implicit_pds_req_i=0,pds_ready_o;
  logic stack_id_i=1; logic [7:0] next_tx_seq_i=5;
  logic rdi_valid_o,rdi_ready_i=1; logic [7:0] rdi_data_o;
  logic pds_done_o,flit_sent_o; logic [7:0] stream_pos_mod256_o; logic stream_idle_o;
  logic [7:0] captured[0:1023];
  integer capture_count=0, sent_count=0;
  always #5 clk_i=~clk_i;
  always @(posedge clk_i) begin
    if(rdi_valid_o && rdi_ready_i) begin
      captured[capture_count]=rdi_data_o;
      capture_count++;
    end
    if(flit_sent_o) sent_count++;
  end
  ucie_pds_stream_tx dut(.*);
  task automatic tick; @(posedge clk_i); #1; endtask
  task automatic send_flit(input logic [7:0] base);
    @(negedge clk_i);
    for(int i=0;i<68;i++) flit_i[i*8+:8]=base+8'(i);
    flit_valid_i=1;
    do @(posedge clk_i); while(!flit_ready_o);
    @(negedge clk_i); flit_valid_i=0;
  endtask
  initial begin
    repeat(2) tick(); rst_ni=1;
    send_flit(8'h00);
    // Fill the serializer's prefetch slot while the first 68-byte flit is
    // still being emitted. The second flit must follow with no bubble.
    send_flit(8'h80);
    wait(capture_count==136);
    if(sent_count!=2) $fatal(1,"flit completion pulses not aligned with final-byte handshakes");
    for(int i=0;i<68;i++) begin
      if(captured[i]!==8'(i)) $fatal(1,"first flit byte %0d mismatch",i);
      if(captured[68+i]!==8'h80+8'(i)) $fatal(1,"second flit byte %0d mismatch",i);
    end

    @(negedge clk_i); pds_req_i=1;
    @(posedge clk_i);
    @(negedge clk_i); pds_req_i=0;
    wait(pds_done_o); #1;
    if(capture_count!=512) $fatal(1,"explicit PDS transfer ended at byte %0d, expected 512",capture_count);
    // At byte position 136, marker -> 64B alignment -> >=128 zeros ->
    // 256B transfer multiple; S=~(5-1)=FCh and StackID=1.
    if(captured[136]!==8'h3F || captured[137]!==8'hCB) $fatal(1,"PDS marker bytes mismatch");
    for(int i=138;i<512;i++) if(captured[i]!==8'h00) $fatal(1,"non-zero PDS padding at %0d",i);
    if(stream_pos_mod256_o!=0) $fatal(1,"PDS did not return to 256-byte boundary");

    send_flit(8'h20);
    wait(capture_count==580);
    // Implicit PDS has no token; align with zeros after the current flit.
    @(negedge clk_i); implicit_pds_req_i=1;
    @(posedge clk_i);
    @(negedge clk_i); implicit_pds_req_i=0;
    wait(pds_done_o); #1;
    if(capture_count!=768) $fatal(1,"implicit PDS fill ended at %0d, expected 768",capture_count);
    for(int i=580;i<768;i++) if(captured[i]!==8'h00) $fatal(1,"implicit PDS emitted non-zero byte at %0d",i);
    if(stream_pos_mod256_o!=0) $fatal(1,"implicit PDS did not align to 256B boundary");
    $display("PASS: continuous flits, explicit PDS, implicit PDS, back-to-back byte alignment"); $finish;
  end
endmodule
