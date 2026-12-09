// Independent UCIe FDI/RDI sideband credit loop.
// One credit covers a complete sideband transaction (64-bit header and its
// optional 64-bit data). A design-time receiver allocation is 0..32 credits.
module ucie_sideband_credit_ctrl #(
    parameter int INITIAL_CREDITS = 4
) (
    input  logic       clk_i,
    input  logic       rst_ni,
    input  logic       tx_consume_i,
    input  logic       credit_return_i,
    output logic       credit_available_o,
    output logic [5:0] credit_count_o,
    output logic       credit_underflow_o,
    output logic       credit_overflow_o
);
    logic [5:0] credits_q;
    initial begin
        if (INITIAL_CREDITS < 0 || INITIAL_CREDITS > 32)
            $error("INITIAL_CREDITS must be in the range 0..32");
    end
    assign credit_available_o = (credits_q != 0);
    assign credit_count_o = credits_q;

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            credits_q <= 6'(INITIAL_CREDITS);
            credit_underflow_o <= 1'b0;
            credit_overflow_o <= 1'b0;
        end else begin
            credit_underflow_o <= 1'b0;
            credit_overflow_o <= 1'b0;
            case ({tx_consume_i, credit_return_i})
                2'b10: begin
                    if (credits_q != 0) credits_q <= credits_q - 6'd1;
                    else credit_underflow_o <= 1'b1;
                end
                2'b01: begin
                    if (credits_q < 6'd32) credits_q <= credits_q + 6'd1;
                    else credit_overflow_o <= 1'b1;
                end
                default: credits_q <= credits_q;
            endcase
        end
    end
endmodule
