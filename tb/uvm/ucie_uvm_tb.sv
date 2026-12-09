module ucie_uvm_tb;
  import uvm_pkg::*;
  import ucie_uvm_pkg::*;
  logic clk=0;
  ucie_flit_if vif(clk);
  always #5 clk=~clk;
  initial begin
    vif.rst_n=0; vif.out_ready=1; vif.in_valid=0;
    repeat(3) @(posedge clk);
    vif.rst_n=1;
    uvm_config_db#(virtual ucie_flit_if)::set(null,"*","vif",vif);
    run_test("ucie_smoke_test");
  end
  ucie_flit_formatter dut(
    .clk_i(clk), .rst_ni(vif.rst_n), .valid_i(vif.in_valid), .ready_o(vif.in_ready),
    .header_i(vif.header), .payload_i(vif.payload), .crc_i(vif.crc),
    .valid_o(vif.out_valid), .ready_i(vif.out_ready), .flit_o(vif.flit)
  );
endmodule
