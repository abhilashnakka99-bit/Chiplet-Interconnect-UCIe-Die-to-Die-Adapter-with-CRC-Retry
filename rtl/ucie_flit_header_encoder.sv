// UCIe 1.1 Format 2 retry-enabled header encoder for Streaming Protocol.
// PDS is generated separately because it is a variable-size stream token.
module ucie_flit_header_encoder (
    input  logic [1:0] mode_i,       // 00 DATA, 01 NOP, 10 ACK, 11 NAK
    input  logic       stack_id_i,
    input  logic [7:0] seq_num_i,    // DATA/NOP sequence, ACKed sequence, or NAK next sequence N
    output logic [15:0] header_o,    // Byte 0 in [7:0], Byte 1 in [15:8]
    output logic        header_valid_o
);
    localparam logic [1:0] MODE_DATA = 2'b00;
    localparam logic [1:0] MODE_NOP  = 2'b01;
    localparam logic [1:0] MODE_ACK  = 2'b10;
    localparam logic [1:0] MODE_NAK  = 2'b11;
    logic [1:0] protocol_id, ack_nak;
    logic [7:0] wire_seq;

    always_comb begin
        protocol_id = 2'b00;
        ack_nak = 2'b00;
        wire_seq = seq_num_i;
        header_valid_o = (seq_num_i != 8'h00);
        case (mode_i)
            MODE_DATA: begin protocol_id = 2'b01; end
            MODE_NOP:  begin protocol_id = 2'b00; end
            MODE_ACK:  begin protocol_id = 2'b00; ack_nak = 2'b01; end
            MODE_NAK: begin
                protocol_id = 2'b00;
                ack_nak = 2'b10;
                wire_seq = (seq_num_i == 8'h01) ? 8'hFF : (seq_num_i - 8'd1);
            end
            default: header_valid_o = 1'b0;
        endcase
        // Header Byte 0: Protocol ID, Stack ID, PDS=0, sequence S[7:4].
        header_o[7:0] = {protocol_id, stack_id_i, 1'b0, wire_seq[7:4]};
        // Header Byte 1: regular header, ACK/NAK field, sequence S[3:0].
        header_o[15:8] = {2'b00, ack_nak, wire_seq[3:0]};
    end
endmodule
