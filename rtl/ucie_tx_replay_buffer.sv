// Bounded transmit replay queue for 8-bit explicit sequence numbers.
// ACK is cumulative through ACK_S. NAK and timeout start go-back-N replay.
// Sequence 0 is reserved; the sequence allocator wraps 255 -> 1.
module ucie_tx_replay_buffer #(
    parameter int DEPTH=8,
    parameter int PTR_W=$clog2(DEPTH),
    parameter int COUNT_W=$clog2(DEPTH+1)
) (
    input logic clk_i, input logic rst_ni,
    input logic enqueue_valid_i, output logic enqueue_ready_o,
    input logic [543:0] enqueue_flit_i,
    input logic ack_valid_i, input logic [7:0] ack_seq_i,
    input logic nak_valid_i, input logic [7:0] nak_seq_i,
    input logic timeout_nak_valid_i, input logic [7:0] timeout_nak_seq_i,
    output logic retry_ctrl_ready_o,
    output logic tx_valid_o, input logic tx_ready_i, output logic [543:0] tx_flit_o,
    output logic [COUNT_W-1:0] occupancy_o,
    output logic replay_active_o, output logic replay_start_o,
    output logic oldest_unacked_valid_o, output logic [7:0] oldest_unacked_seq_o,
    output logic overflow_o, output logic bad_ack_o, output logic bad_nak_o
);
    logic [543:0] flit_mem [0:DEPTH-1];
    logic [7:0] seq_mem [0:DEPTH-1];
    logic [PTR_W-1:0] head_q, tail_q, send_q, replay_ptr_q;
    logic [COUNT_W-1:0] replay_remaining_q, count_q, sent_q;
    logic replay_active_q;

    logic [PTR_W-1:0] head_d, tail_d, send_d, replay_ptr_d;
    logic [COUNT_W-1:0] replay_remaining_d, count_d, sent_d;
    logic replay_active_d;
    logic [PTR_W-1:0] scan_ptr, nak_match_ptr, tx_ptr;
    logic ack_found, nak_found, enqueue_fire, tx_fire, ack_fire, nak_fire;
    logic [COUNT_W-1:0] ack_remove_count, nak_replay_count;
    logic [7:0] nak_seq_effective;
    integer i;

    function automatic logic [PTR_W-1:0] ptr_inc(input logic [PTR_W-1:0] ptr);
        if (ptr == PTR_W'(DEPTH-1)) ptr_inc = '0;
        else ptr_inc = ptr + 1'b1;
    endfunction

    // Keep the queue output valid independent of tx_ready_i. This is a
    // separate combinational cone to avoid ready/valid combinational loops
    // when the queue feeds a byte-stream serializer.
    assign tx_ptr = replay_active_q ? replay_ptr_q : send_q;
    assign tx_valid_o = replay_active_q ? (replay_remaining_q != '0) :
                                          (sent_q < count_q);
    assign tx_flit_o = flit_mem[tx_ptr];
    assign tx_fire = tx_valid_o && tx_ready_i;

    always_comb begin
        nak_seq_effective = timeout_nak_valid_i ? timeout_nak_seq_i : nak_seq_i;
        ack_found = 1'b0;
        nak_found = 1'b0;
        nak_match_ptr = head_q;
        ack_remove_count = '0;
        nak_replay_count = '0;
        scan_ptr = head_q;
        for (i = 0; i < DEPTH; i = i + 1) begin
            if ((i < sent_q) && !ack_found && (seq_mem[scan_ptr] == ack_seq_i)) begin
                ack_found = 1'b1;
                ack_remove_count = COUNT_W'(i+1);
            end
            if ((i < sent_q) && !nak_found && (seq_mem[scan_ptr] == nak_seq_effective)) begin
                nak_found = 1'b1;
                nak_match_ptr = scan_ptr;
                nak_replay_count = sent_q - COUNT_W'(i);
            end
            scan_ptr = ptr_inc(scan_ptr);
        end

        retry_ctrl_ready_o = !(tx_valid_o && !tx_ready_i) &&
                             !(ack_valid_i && (nak_valid_i || timeout_nak_valid_i)) &&
                             !(nak_valid_i && timeout_nak_valid_i);
        ack_fire = ack_valid_i && retry_ctrl_ready_o;
        nak_fire = (nak_valid_i || timeout_nak_valid_i) && retry_ctrl_ready_o;

        enqueue_ready_o = (count_q < COUNT_W'(DEPTH)) || (ack_fire && ack_found);
        enqueue_fire = enqueue_valid_i && enqueue_ready_o;
        occupancy_o = count_q;
        replay_active_o = replay_active_q;
        oldest_unacked_valid_o = (sent_q != '0);
        oldest_unacked_seq_o = (sent_q != '0) ? seq_mem[head_q] : 8'h00;

        head_d = head_q;
        tail_d = tail_q;
        send_d = send_q;
        replay_ptr_d = replay_ptr_q;
        replay_remaining_d = replay_remaining_q;
        count_d = count_q;
        sent_d = sent_q;
        replay_active_d = replay_active_q;

        if (ack_fire && ack_found) begin
            for (i = 0; i < DEPTH; i = i + 1)
                if (i < ack_remove_count) head_d = ptr_inc(head_d);
            count_d = count_d - ack_remove_count;
            sent_d = sent_d - ack_remove_count;
            if (replay_active_q) begin
                replay_ptr_d = head_d;
                replay_remaining_d = sent_d;
                replay_active_d = (sent_d != '0);
            end
        end

        if (tx_fire) begin
            if (replay_active_q) begin
                if (!(ack_fire && ack_found)) begin
                    replay_ptr_d = ptr_inc(replay_ptr_q);
                    replay_remaining_d = replay_remaining_q - 1'b1;
                    if (replay_remaining_q == COUNT_W'(1))
                        replay_active_d = 1'b0;
                end
            end else begin
                send_d = ptr_inc(send_q);
                sent_d = sent_d + 1'b1;
            end
        end

        if (nak_fire && nak_found) begin
            replay_ptr_d = nak_match_ptr;
            replay_remaining_d = nak_replay_count +
                ((!replay_active_q && tx_fire) ? COUNT_W'(1) : '0);
            replay_active_d = (replay_remaining_d != '0);
        end

        if (enqueue_fire) begin
            tail_d = ptr_inc(tail_q);
            count_d = count_d + 1'b1;
        end
    end

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            head_q <= '0;
            tail_q <= '0;
            send_q <= '0;
            replay_ptr_q <= '0;
            replay_remaining_q <= '0;
            count_q <= '0;
            sent_q <= '0;
            replay_active_q <= 1'b0;
            replay_start_o <= 1'b0;
            overflow_o <= 1'b0;
            bad_ack_o <= 1'b0;
            bad_nak_o <= 1'b0;
        end else begin
            head_q <= head_d;
            tail_q <= tail_d;
            send_q <= send_d;
            replay_ptr_q <= replay_ptr_d;
            replay_remaining_q <= replay_remaining_d;
            count_q <= count_d;
            sent_q <= sent_d;
            replay_active_q <= replay_active_d;
            replay_start_o <= nak_fire && nak_found;
            overflow_o <= enqueue_valid_i && !enqueue_ready_o;
            bad_ack_o <= ack_fire && !ack_found;
            bad_nak_o <= nak_fire && !nak_found;
            if (enqueue_fire) begin
                flit_mem[tail_q] <= enqueue_flit_i;
                seq_mem[tail_q] <= {enqueue_flit_i[3:0],enqueue_flit_i[11:8]};
            end
        end
    end

`ifndef SYNTHESIS
    property p_count_bounded;
        @(posedge clk_i) disable iff (!rst_ni) count_q <= COUNT_W'(DEPTH);
    endproperty
    assert property (p_count_bounded);
    property p_tx_stable_when_stalled;
        @(posedge clk_i) disable iff (!rst_ni)
            tx_valid_o && !tx_ready_i |=> tx_valid_o && $stable(tx_flit_o);
    endproperty
    assert property (p_tx_stable_when_stalled);
    property p_retry_onehot;
        @(posedge clk_i) disable iff (!rst_ni)
            !(ack_valid_i && (nak_valid_i || timeout_nak_valid_i)) &&
            !(nak_valid_i && timeout_nak_valid_i);
    endproperty
    assert property (p_retry_onehot);
`endif
endmodule
