// Retry watchdog for UCIe Format-2.
// flit_time_tick_i is an elapsed Flit Time (256B transfer time) event.
// REPLAY_TIMEOUT_FLIT_COUNT saturates at 1FFh and schedules replay at 375.
// Timeout requests stay asserted until the replay queue accepts them.
module ucie_retry_timeout_ctrl #(
    parameter int REPLAY_TIMEOUT_LIMIT=375,
    parameter int SEQ_HANDSHAKE_LIMIT=128
) (
    input logic clk_i, input logic rst_ni,
    input logic link_active_i, input logic flit_time_tick_i,
    input logic flit_tx_fire_i, input logic ack_or_nak_fire_i,
    input logic timeout_replay_accept_i,
    input logic outstanding_valid_i, input logic [7:0] oldest_unacked_seq_i,
    input logic replay_busy_i,
    input logic seq_handshake_active_i, input logic seq_handshake_exit_i,
    output logic timeout_replay_valid_o, output logic [7:0] timeout_replay_seq_o,
    output logic [8:0] replay_timeout_count_o,
    output logic [7:0] seq_handshake_flit_count_o,
    output logic retrain_req_o, output logic timeout_saturated_o
);
    logic [8:0] timeout_count_q;
    logic [7:0] handshake_count_q;
    logic timeout_pending_q, retrain_pending_q;
    logic [7:0] timeout_seq_q;

    assign timeout_replay_valid_o=timeout_pending_q;
    assign timeout_replay_seq_o=timeout_seq_q;
    assign replay_timeout_count_o=timeout_count_q;
    assign seq_handshake_flit_count_o=handshake_count_q;
    assign retrain_req_o=retrain_pending_q;
    assign timeout_saturated_o=(timeout_count_q==9'h1ff);

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if(!rst_ni) begin
            timeout_count_q<=9'd0;
            handshake_count_q<=8'd0;
            timeout_pending_q<=1'b0;
            timeout_seq_q<=8'h00;
            retrain_pending_q<=1'b0;
        end else begin
            if(!link_active_i || ack_or_nak_fire_i || timeout_replay_accept_i)
                timeout_count_q<=9'd0;
            else if(flit_time_tick_i && !flit_tx_fire_i && timeout_count_q!=9'h1ff) begin
                timeout_count_q<=timeout_count_q+9'd1;
                if(((timeout_count_q+9'd1)>=9'(REPLAY_TIMEOUT_LIMIT)) &&
                   outstanding_valid_i && !replay_busy_i && !timeout_pending_q) begin
                    timeout_pending_q<=1'b1;
                    timeout_seq_q<=oldest_unacked_seq_i;
                end
            end

            if(timeout_replay_accept_i || ack_or_nak_fire_i || !link_active_i)
                timeout_pending_q<=1'b0;

            if(!seq_handshake_active_i || seq_handshake_exit_i || !link_active_i) begin
                handshake_count_q<=8'd0;
                if(seq_handshake_exit_i || !link_active_i)
                    retrain_pending_q<=1'b0;
            end else if(flit_tx_fire_i && handshake_count_q<8'(SEQ_HANDSHAKE_LIMIT)) begin
                handshake_count_q<=handshake_count_q+8'd1;
                if((handshake_count_q+8'd1)>=8'(SEQ_HANDSHAKE_LIMIT))
                    retrain_pending_q<=1'b1;
            end
        end
    end
endmodule
