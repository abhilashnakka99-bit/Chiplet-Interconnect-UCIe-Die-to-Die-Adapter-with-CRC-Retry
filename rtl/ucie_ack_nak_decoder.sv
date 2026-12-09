// Decode retry control fields from a UCIe 1.1 Format 2 retry-enabled header.
// ACK carries acknowledged S. NAK carries N-1 (or 255 for N=1).
// Normalize the NAK field to the first sequence N requested for replay.
module ucie_ack_nak_decoder (
    input logic [15:0] header_i,
    output logic ack_valid_o,
    output logic [7:0] ack_seq_o,
    output logic nak_valid_o,
    output logic [7:0] nak_seq_o,
    output logic protocol_error_o
);
    logic [1:0] ack_nak;
    logic [7:0] wire_seq;
    logic control_header;
    assign ack_nak = header_i[13:12];
    assign wire_seq = {header_i[3:0], header_i[11:8]};
    assign control_header = (header_i[7:6] == 2'b00) && (header_i[15:14] == 2'b00);

    always_comb begin
        ack_valid_o = 1'b0;
        ack_seq_o = wire_seq;
        nak_valid_o = 1'b0;
        nak_seq_o = 8'h00;
        protocol_error_o = 1'b0;
        if (ack_nak == 2'b11) begin
            protocol_error_o = 1'b1;
        end else if (ack_nak != 2'b00) begin
            if (!control_header) begin
                protocol_error_o = 1'b1;
            end else if (wire_seq != 8'h00) begin
                if (ack_nak == 2'b01) begin
                    ack_valid_o = 1'b1;
                end else begin
                    nak_valid_o = 1'b1;
                    nak_seq_o = (wire_seq == 8'hFF) ? 8'h01 : (wire_seq + 8'd1);
                end
            end
        end
        // Sequence S=0 means no ACK/NAK is being sent.
    end
endmodule
