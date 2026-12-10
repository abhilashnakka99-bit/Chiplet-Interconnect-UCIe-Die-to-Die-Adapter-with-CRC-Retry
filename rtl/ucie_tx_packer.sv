// =============================================================================
// ucie_tx_packer.sv
// -----------------------------------------------------------------------------
// Flit PACKING for the protocol-layer interface.
//
// The protocol layer hands us data in 32-byte beats (lp_valid/lp_data, with
// pl_trdy as "ready"). Two beats make one 64-byte flit payload, which is
// then passed to the retry block (pay_valid/pay_data/pay_ready).
//
//      beat 0  -> payload[255:0]
//      beat 1  -> payload[511:256]
//
// Handshake rule (same as AXI-Stream): a beat transfers on a clock edge
// where lp_valid && pl_trdy are both 1.
//
// accept_new_i lets the link state machine stop NEW flits from starting
// (e.g. when the link is retraining or entering a low-power state). A flit
// whose first beat was already taken is always allowed to finish, so the
// packer never gets stuck holding half a flit.
// =============================================================================
module ucie_tx_packer
(
  input  logic                 clk,
  input  logic                 rst_n,
  input  logic                 srst,          // synchronous flush

  input  logic                 accept_new_i,  // may start a new flit?

  // protocol layer side (FDI-like)
  input  logic                 lp_valid,
  input  logic [ucie_pkg::FDI_W-1:0]     lp_data,
  output logic                 pl_trdy,

  // retry-buffer side
  output logic                 pay_valid,
  output logic [ucie_pkg::PAYLOAD_W-1:0] pay_data,
  input  logic                 pay_ready,

  output logic                 empty_o        // nothing buffered (for PM drain)
);

  logic             have_lo;     // beat 0 is stored, waiting for beat 1
  logic [ucie_pkg::FDI_W-1:0] lo_q;

  // Beat 1 can be taken if the output register is free (or freeing now).
  logic can_take_hi;
  assign can_take_hi = !pay_valid || pay_ready;

  assign pl_trdy = have_lo ? can_take_hi : accept_new_i;

  logic xfer;
  assign xfer = lp_valid && pl_trdy;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      have_lo   <= 1'b0;
      lo_q      <= '0;
      pay_valid <= 1'b0;
      pay_data  <= '0;
    end else if (srst) begin
      have_lo   <= 1'b0;
      pay_valid <= 1'b0;
    end else begin
      // output register drains when the retry block takes it
      if (pay_valid && pay_ready) pay_valid <= 1'b0;

      if (xfer) begin
        if (!have_lo) begin
          lo_q    <= lp_data;          // first half
          have_lo <= 1'b1;
        end else begin
          pay_data  <= {lp_data, lo_q}; // second half completes the flit
          pay_valid <= 1'b1;
          have_lo   <= 1'b0;
        end
      end
    end
  end

  assign empty_o = !have_lo && !pay_valid;

endmodule
