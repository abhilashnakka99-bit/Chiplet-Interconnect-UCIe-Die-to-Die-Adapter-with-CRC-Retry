// Receive-side CRC validation and payload extraction for regular 68B flits.
// A CRC failure is consumed and reported; invalid payload is never forwarded.
module ucie_rx_flit_checker (
    input logic clk_i, input logic rst_ni,
    input logic flit_valid_i, output logic flit_ready_o,
    input logic [543:0] flit_i,
    output logic payload_valid_o, input logic payload_ready_i,
    output logic [15:0] header_o,
    output logic [511:0] payload_o,
    output logic crc_error_o
);
    logic [15:0] crc_expected;
    logic crc_ok, payload_valid_q, accept_flit;
    logic [15:0] header_q;
    logic [511:0] payload_q;
    ucie_crc16_check u_crc_check (
        .flit_i(flit_i), .crc_expected_o(crc_expected), .crc_ok_o(crc_ok)
    );
    assign flit_ready_o = !payload_valid_q || payload_ready_i;
    assign accept_flit = flit_valid_i && flit_ready_o;
    assign payload_valid_o = payload_valid_q;
    assign header_o = header_q;
    assign payload_o = payload_q;
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            payload_valid_q <= 1'b0;
            header_q <= '0;
            payload_q <= '0;
            crc_error_o <= 1'b0;
        end else begin
            crc_error_o <= 1'b0;
            if (flit_ready_o) begin
                payload_valid_q <= flit_valid_i && crc_ok;
                if (accept_flit && crc_ok) begin
                    header_q <= flit_i[15:0];
                    payload_q <= flit_i[527:16];
                end
                if (accept_flit && !crc_ok) crc_error_o <= 1'b1;
            end
        end
    end
`ifndef SYNTHESIS
    property p_no_invalid_payload;
        @(posedge clk_i) disable iff (!rst_ni)
            crc_error_o |-> !payload_valid_o;
    endproperty
    assert property (p_no_invalid_payload);
`endif
endmodule
