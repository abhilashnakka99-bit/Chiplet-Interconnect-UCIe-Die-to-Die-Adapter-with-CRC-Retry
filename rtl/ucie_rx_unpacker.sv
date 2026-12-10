// =============================================================================
// ucie_rx_unpacker.sv
// -----------------------------------------------------------------------------
// Flit UNPACKING towards the protocol layer.
//
// A verified, in-order 64-byte payload from the retry receiver is split into
// two 32-byte beats on pl_valid/pl_data (low half first).
//
// Like UCIe FDI, the receive path has NO back-pressure: the protocol layer
// must take every beat. That works because the retry transmitter sends at
// most one DATA flit every two cycles (see ucie_retry_tx "pacing"), which is
// exactly the rate two beats can leave here. An SVA checks that a new flit
// never arrives while the upper half is still waiting (overflow_o).
// =============================================================================
module ucie_rx_unpacker
(
  input  logic                 clk,
  input  logic                 rst_n,
  input  logic                 srst,

  input  logic                 in_valid,
  input  logic [ucie_pkg::PAYLOAD_W-1:0] in_data,

  output logic                 pl_valid,
  output logic [ucie_pkg::FDI_W-1:0]     pl_data,

  output logic                 overflow_o
);

  logic             have_hi;
  logic [ucie_pkg::FDI_W-1:0] hi_q;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      have_hi  <= 1'b0;
      hi_q     <= '0;
      pl_valid <= 1'b0;
      pl_data  <= '0;
    end else if (srst) begin
      have_hi  <= 1'b0;
      pl_valid <= 1'b0;
    end else if (in_valid) begin
      pl_valid <= 1'b1;
      pl_data  <= in_data[ucie_pkg::FDI_W-1:0];          // beat 0 now
      hi_q     <= in_data[ucie_pkg::PAYLOAD_W-1:ucie_pkg::FDI_W];  // beat 1 next cycle
      have_hi  <= 1'b1;
    end else if (have_hi) begin
      pl_valid <= 1'b1;
      pl_data  <= hi_q;
      have_hi  <= 1'b0;
    end else begin
      pl_valid <= 1'b0;
    end
  end

  assign overflow_o = in_valid && have_hi;

endmodule
