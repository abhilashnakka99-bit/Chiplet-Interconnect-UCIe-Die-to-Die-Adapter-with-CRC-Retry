// Digital behavioral mainband channel model for verification.
// Models backpressure, corruption and drop injection; no analog PHY/BER/timing.
module ucie_behavioral_phy #(
    parameter int WIDTH=544
) (
    input logic clk_i, input logic rst_ni,
    input logic tx_valid_i, output logic tx_ready_o, input logic [WIDTH-1:0] tx_data_i,
    input logic [WIDTH-1:0] error_mask_i, input logic drop_i,
    output logic rx_valid_o, input logic rx_ready_i, output logic [WIDTH-1:0] rx_data_o,
    output logic error_injected_o, output logic drop_event_o,
    output logic [31:0] injected_count_o, output logic [31:0] dropped_count_o
);
    logic [WIDTH-1:0] data_q;
    logic valid_q, error_q, drop_q;
    assign tx_ready_o = !valid_q || rx_ready_i;
    assign rx_valid_o = valid_q;
    assign rx_data_o = data_q;
    assign error_injected_o = error_q;
    assign drop_event_o = drop_q;
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            valid_q <= 1'b0; data_q <= '0; error_q <= 1'b0; drop_q <= 1'b0;
            injected_count_o <= '0; dropped_count_o <= '0;
        end else begin
            error_q <= 1'b0;
            drop_q <= 1'b0;
            if (tx_ready_o) begin
                valid_q <= tx_valid_i && !drop_i;
                if (tx_valid_i && !drop_i) begin
                    data_q <= tx_data_i ^ error_mask_i;
                    error_q <= |error_mask_i;
                    if (|error_mask_i) injected_count_o <= injected_count_o + 1'b1;
                end
                if (tx_valid_i && drop_i) begin
                    drop_q <= 1'b1;
                    dropped_count_o <= dropped_count_o + 1'b1;
                end
            end
        end
    end
endmodule
