// Bidirectional abstract packet transport between two adapter endpoints.
// Packet framing, sideband CRC, arbitration, credits and electrical PHY are omitted.
module ucie_sideband_channel #(
    parameter int WIDTH=64
) (
    input logic clk_i, input logic rst_ni,
    input logic a_tx_valid_i, output logic a_tx_ready_o, input logic [WIDTH-1:0] a_tx_data_i,
    output logic a_rx_valid_o, input logic a_rx_ready_i, output logic [WIDTH-1:0] a_rx_data_o,
    input logic b_tx_valid_i, output logic b_tx_ready_o, input logic [WIDTH-1:0] b_tx_data_i,
    output logic b_rx_valid_o, input logic b_rx_ready_i, output logic [WIDTH-1:0] b_rx_data_o
);
    logic [WIDTH-1:0] a_to_b_q, b_to_a_q;
    logic a_to_b_valid_q, b_to_a_valid_q;
    assign a_tx_ready_o = !a_to_b_valid_q || b_rx_ready_i;
    assign b_rx_valid_o = a_to_b_valid_q;
    assign b_rx_data_o = a_to_b_q;
    assign b_tx_ready_o = !b_to_a_valid_q || a_rx_ready_i;
    assign a_rx_valid_o = b_to_a_valid_q;
    assign a_rx_data_o = b_to_a_q;
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            a_to_b_valid_q <= 1'b0; b_to_a_valid_q <= 1'b0;
            a_to_b_q <= '0; b_to_a_q <= '0;
        end else begin
            if (a_tx_ready_o) begin
                a_to_b_valid_q <= a_tx_valid_i;
                if (a_tx_valid_i) a_to_b_q <= a_tx_data_i;
            end
            if (b_tx_ready_o) begin
                b_to_a_valid_q <= b_tx_valid_i;
                if (b_tx_valid_i) b_to_a_q <= b_tx_data_i;
            end
        end
    end
endmodule
