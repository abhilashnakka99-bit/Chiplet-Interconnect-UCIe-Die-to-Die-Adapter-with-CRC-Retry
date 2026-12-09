interface ucie_flit_if(input logic clk);
  logic rst_n;
  logic in_valid, in_ready;
  logic [15:0] header;
  logic [511:0] payload;
  logic [15:0] crc;
  logic out_valid, out_ready;
  logic [543:0] flit;
endinterface
