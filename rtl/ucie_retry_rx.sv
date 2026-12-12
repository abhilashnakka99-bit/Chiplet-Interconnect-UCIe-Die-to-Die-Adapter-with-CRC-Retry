// =============================================================================
// ucie_retry_rx.sv
// -----------------------------------------------------------------------------
// Receive half of the Flit-mode Retry mechanism.
//
// For every flit received while rx_en_i = 1:
//
//   CRC bad   -> drop it. If we have not already asked, request a NAK(E),
//                where E = next sequence number we expect.
//   CRC good  -> 1. Pass the piggy-backed ACK/NAK to OUR transmitter
//                   (rem_ack_* / rem_nak_*), it is about OUR outgoing flits.
//                2. If it is a DATA flit, compare its seq with E:
//                     seq == E      : in order -> deliver, E++, request ACK
//                     seq  > E      : a flit was lost -> NAK(E) (once)
//                     seq  < E      : duplicate from a replay -> drop,
//                                     re-ACK(E-1) in case our ACK was lost
//
// "Once": after a NAK is scheduled we do not send another until the expected
// flit arrives (nak_sched). If the replay is ALSO corrupted, the sender's
// replay timer recovers. This mirrors PCIe/UCIe "NAK scheduled" behaviour.
//
// Modulo-64 compare: diff = seq - E. diff in 1..31 => ahead, 32..63 => behind.
//
// Pipeline (for timing): stage B checks the CRC, stage C does the sequence
// logic; outputs are registered after stage C.
// =============================================================================
module ucie_retry_rx
(
  input  logic                 clk,
  input  logic                 rst_n,
  input  logic                 srst,

  input  logic                 rx_en_i,
  input  logic                 flit_valid,
  input  logic [ucie_pkg::FLIT_W-1:0]    flit,

  // in-order payload to the unpacker
  output logic                 deliver_valid,
  output logic [ucie_pkg::PAYLOAD_W-1:0] deliver_data,

  // partner's ACK/NAK about our TX flits
  output logic                 rem_ack_valid,
  output logic [ucie_pkg::SEQ_W-1:0]     rem_ack_seq,
  output logic                 rem_nak_valid,
  output logic [ucie_pkg::SEQ_W-1:0]     rem_nak_seq,

  // ACK/NAK we want our TX to send
  output logic                 loc_cmd_valid,
  output logic [1:0]           loc_cmd,
  output logic [ucie_pkg::SEQ_W-1:0]     loc_cmd_seq,

  // event pulses for counters / coverage / SVA
  output logic                 crc_err_o,
  output logic                 seq_ahead_o,
  output logic                 seq_dup_o,
  output logic                 nak_sent_o,
  output logic [ucie_pkg::SEQ_W-1:0]     exp_seq_o
);

  // ---------------------------------------------------------- stage B
  // TIMING: the 528-bit CRC check gets its own clock cycle. Stage B
  // registers the flit fields and the CRC verdict; stage C (below) makes the
  // sequence-number decisions from these registers.
  logic [ucie_pkg::CRC_W-1:0] in_crc, calc_crc;
  assign in_crc = flit[ucie_pkg::FLIT_W-1 -: ucie_pkg::CRC_W];
  ucie_crc16 u_crc (.data_i(flit[ucie_pkg::CRC_DATA_W-1:0]), .crc_o(calc_crc));

  logic                           v, crc_ok;      // stage-B registers
  logic [ucie_pkg::HDR_W-1:0]     hdr;
  logic [ucie_pkg::PAYLOAD_W-1:0] pay;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      v      <= 1'b0;
      crc_ok <= 1'b0;
      hdr    <= '0;
      pay    <= '0;
    end else if (srst) begin
      v      <= 1'b0;
    end else begin
      v      <= rx_en_i && flit_valid;
      crc_ok <= (calc_crc == in_crc);
      hdr    <= flit[ucie_pkg::HDR_W-1:0];
      pay    <= flit[ucie_pkg::HDR_W +: ucie_pkg::PAYLOAD_W];
    end
  end

  // ---------------------------------------------------------- stage C decode
  logic [1:0]                 h_type, h_ack;
  logic [ucie_pkg::SEQ_W-1:0] h_seq, h_ackseq;
  assign h_type   = hdr[15:14];
  assign h_ack    = hdr[13:12];
  assign h_seq    = hdr[11:6];
  assign h_ackseq = hdr[5:0];

  logic [ucie_pkg::SEQ_W-1:0] exp_seq;
  logic                       nak_sched;
  assign exp_seq_o = exp_seq;

  logic                       is_data;
  logic [ucie_pkg::SEQ_W-1:0] diff;
  assign is_data = (h_type == ucie_pkg::FT_DATA);
  assign diff    = h_seq - exp_seq;

  logic in_order, ahead, dup, bad_crc;
  assign bad_crc  = v && !crc_ok;
  assign in_order = v && crc_ok && is_data && (diff == 0);
  assign ahead    = v && crc_ok && is_data && (diff != 0) && !diff[ucie_pkg::SEQ_W-1];
  assign dup      = v && crc_ok && is_data &&  diff[ucie_pkg::SEQ_W-1];

  logic want_nak;
  assign want_nak = (bad_crc || ahead) && !nak_sched;

  // ---------------------------------------------------------- registers
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      exp_seq       <= '0;
      nak_sched     <= 1'b0;
      deliver_valid <= 1'b0;
      deliver_data  <= '0;
      rem_ack_valid <= 1'b0;
      rem_ack_seq   <= '0;
      rem_nak_valid <= 1'b0;
      rem_nak_seq   <= '0;
      loc_cmd_valid <= 1'b0;
      loc_cmd       <= ucie_pkg::AC_NONE;
      loc_cmd_seq   <= '0;
    end else if (srst) begin
      exp_seq       <= '0;
      nak_sched     <= 1'b0;
      deliver_valid <= 1'b0;
      rem_ack_valid <= 1'b0;
      rem_nak_valid <= 1'b0;
      loc_cmd_valid <= 1'b0;
    end else begin
      // 1. piggy-backed ACK/NAK for our transmitter (only trust good CRC)
      rem_ack_valid <= v && crc_ok && (h_ack == ucie_pkg::AC_ACK);
      rem_nak_valid <= v && crc_ok && (h_ack == ucie_pkg::AC_NAK);
      rem_ack_seq   <= h_ackseq;
      rem_nak_seq   <= h_ackseq;

      // 2. data delivery
      deliver_valid <= in_order;
      if (in_order) begin
        deliver_data <= pay;
        exp_seq      <= exp_seq + 1'b1;
        nak_sched    <= 1'b0;
      end

      // 3. what should our TX tell the partner?
      loc_cmd_valid <= 1'b0;
      if (want_nak) begin
        loc_cmd_valid <= 1'b1;
        loc_cmd       <= ucie_pkg::AC_NAK;
        loc_cmd_seq   <= exp_seq;
        nak_sched     <= 1'b1;
      end else if (in_order) begin
        loc_cmd_valid <= 1'b1;
        loc_cmd       <= ucie_pkg::AC_ACK;
        loc_cmd_seq   <= h_seq;
      end else if (dup) begin
        loc_cmd_valid <= 1'b1;
        loc_cmd       <= ucie_pkg::AC_ACK;
        loc_cmd_seq   <= exp_seq - 1'b1;
      end
    end
  end

  assign crc_err_o   = bad_crc;
  assign seq_ahead_o = ahead;
  assign seq_dup_o   = dup;
  assign nak_sent_o  = want_nak;

endmodule
