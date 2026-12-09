// UCIe 1.1-inspired Format 2 regular 68B flit formatter.
// PDS is intentionally excluded: it is a variable-size token handled separately.
module ucie_flit_formatter (
    input logic clk_i, input logic rst_ni,
    input logic valid_i, output logic ready_o,
    input logic [15:0] header_i,
    input logic [511:0] payload_i,
    input logic [15:0] crc_i,
    output logic valid_o, input logic ready_i,
    output logic [543:0] flit_o
);
    logic [543:0] flit_d, flit_q;
    logic valid_q;
    assign flit_d = {crc_i, payload_i, header_i};
    assign ready_o = !valid_q || ready_i;
    assign valid_o = valid_q;
    assign flit_o = flit_q;
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            valid_q <= 1'b0;
            flit_q <= '0;
        end else if (ready_o) begin
            valid_q <= valid_i;
            if (valid_i) flit_q <= flit_d;
        end
    end
`ifndef SYNTHESIS
    property p_output_stable_when_stalled;
        @(posedge clk_i) disable iff (!rst_ni)
            valid_o && !ready_i |=> valid_o && $stable(flit_o);
    endproperty
    assert property (p_output_stable_when_stalled);
`endif
endmodule
