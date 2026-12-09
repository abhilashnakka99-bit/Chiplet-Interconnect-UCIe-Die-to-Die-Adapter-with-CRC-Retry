// Continuous byte-stream transmitter for UCIe Format-2 flits.
// Two flits may be buffered so a following 68B flit starts on the next byte
// without an inter-flit bubble. PDS waits until all accepted flits drain.
// Explicit PDS emits its 2B marker; implicit PDS emits fill only.
module ucie_pds_stream_tx (
    input logic clk_i, input logic rst_ni,
    input logic flit_valid_i, output logic flit_ready_o, input logic [543:0] flit_i,
    input logic pds_req_i, input logic implicit_pds_req_i, output logic pds_ready_o,
    input logic stack_id_i, input logic [7:0] next_tx_seq_i,
    output logic rdi_valid_o, input logic rdi_ready_i, output logic [7:0] rdi_data_o,
    output logic pds_done_o, output logic flit_sent_o,
    output logic [7:0] stream_pos_mod256_o, output logic stream_idle_o
);
    typedef enum logic [2:0] {ST_IDLE,ST_FLIT,ST_PDS_HEADER,ST_PDS_PAD,ST_PDS_ZERO} state_t;
    state_t state_q;
    logic [543:0] active_flit_q, prefetch_flit_q;
    logic active_valid_q, prefetch_valid_q;
    logic [6:0] flit_byte_q;
    logic header_byte_q, stack_id_q;
    logic [7:0] pds_seq_q, stream_pos_q;
    logic [6:0] pad_remaining_q;
    logic [8:0] zero_remaining_q;
    logic [7:0] pad_calc, pos_after_pad;
    logic [8:0] zero_calc;
    logic stream_fire, flit_accept, final_byte_fire;
    logic explicit_start, implicit_start;

    // Output mux depends only on registered serializer state.
    always_comb begin
        rdi_valid_o = 1'b0;
        rdi_data_o  = 8'h00;
        case (state_q)
            ST_FLIT: begin
                rdi_valid_o = active_valid_q;
                rdi_data_o  = active_flit_q[flit_byte_q*8 +: 8];
            end
            ST_PDS_HEADER: begin
                rdi_valid_o = 1'b1;
                rdi_data_o  = !header_byte_q ?
                    {2'b00,stack_id_q,1'b1,pds_seq_q[7:4]} :
                    {2'b11,2'b00,pds_seq_q[3:0]};
            end
            ST_PDS_PAD, ST_PDS_ZERO: begin
                rdi_valid_o = 1'b1;
                rdi_data_o  = 8'h00;
            end
            default: begin end
        endcase
    end

    // Handshake equations are continuous assignments so flit_valid_i cannot
    // feed back through the flit_ready_o combinational cone.
    assign stream_fire     = rdi_valid_o && rdi_ready_i;
    assign final_byte_fire = (state_q == ST_FLIT) && stream_fire &&
                             (flit_byte_q == 7'd67);
    assign flit_accept     = flit_valid_i && flit_ready_o;

    // This block computes readiness only from state and downstream byte
    // acceptance. It is intentionally independent of flit_valid_i.
    always_comb begin
        flit_ready_o = 1'b0;
        if ((state_q == ST_IDLE) && !active_valid_q && !prefetch_valid_q &&
            !pds_req_i && !implicit_pds_req_i)
            flit_ready_o = 1'b1;
        else if ((state_q == ST_FLIT) && !pds_req_i && !implicit_pds_req_i &&
                 (!prefetch_valid_q || final_byte_fire))
            flit_ready_o = 1'b1;

        pds_ready_o = (state_q == ST_IDLE) && !active_valid_q && !prefetch_valid_q;
        explicit_start = pds_req_i && pds_ready_o;
        implicit_start = implicit_pds_req_i && pds_ready_o;
        stream_idle_o = pds_ready_o;
    end

    always_comb begin
        if (state_q == ST_IDLE && !active_valid_q && !prefetch_valid_q &&
            (explicit_start || implicit_start)) begin
            if (explicit_start)
                pad_calc = (8'd64 - ((stream_pos_q + 8'd2) & 8'h3f)) & 8'h3f;
            else
                pad_calc = (8'd64 - (stream_pos_q & 8'h3f)) & 8'h3f;
        end else begin
            pad_calc = 8'd0;
        end

        if (explicit_start)
            pos_after_pad = stream_pos_q + 8'd2 + pad_calc;
        else if (implicit_start)
            pos_after_pad = stream_pos_q + pad_calc;
        else
            pos_after_pad = stream_pos_q;

        // At least 128 zero bytes, then extend to the next 256B boundary.
        zero_calc = 9'd128 +
                    ((9'd256 - (({1'b0,pos_after_pad} + 9'd128) & 9'h0ff)) & 9'h0ff);
    end

    assign stream_pos_mod256_o = stream_pos_q;

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            state_q            <= ST_IDLE;
            active_flit_q      <= '0;
            prefetch_flit_q    <= '0;
            active_valid_q     <= 1'b0;
            prefetch_valid_q   <= 1'b0;
            flit_byte_q        <= '0;
            header_byte_q      <= 1'b0;
            stack_id_q         <= 1'b0;
            pds_seq_q          <= '0;
            stream_pos_q       <= '0;
            pad_remaining_q    <= '0;
            zero_remaining_q  <= '0;
            pds_done_o         <= 1'b0;
            flit_sent_o        <= 1'b0;
        end else begin
            pds_done_o  <= 1'b0;
            flit_sent_o <= 1'b0;

            if (state_q == ST_IDLE) begin
                if (explicit_start) begin
                    pds_seq_q       <= ~(next_tx_seq_i - 8'd1);
                    stack_id_q      <= stack_id_i;
                    pad_remaining_q <= pad_calc[6:0];
                    zero_remaining_q <= zero_calc;
                    header_byte_q   <= 1'b0;
                    state_q         <= ST_PDS_HEADER;
                end else if (implicit_start) begin
                    pad_remaining_q  <= pad_calc[6:0];
                    zero_remaining_q <= zero_calc;
                    state_q          <= (pad_calc != 0) ? ST_PDS_PAD : ST_PDS_ZERO;
                end else if (flit_accept) begin
                    active_flit_q  <= flit_i;
                    active_valid_q <= 1'b1;
                    flit_byte_q    <= 7'd0;
                    state_q        <= ST_FLIT;
                end
            end else if (stream_fire) begin
                stream_pos_q <= stream_pos_q + 8'd1;
                case (state_q)
                    ST_FLIT: begin
                        if (!final_byte_fire) begin
                            flit_byte_q <= flit_byte_q + 7'd1;
                            if (flit_accept && !prefetch_valid_q) begin
                                prefetch_flit_q  <= flit_i;
                                prefetch_valid_q <= 1'b1;
                            end
                        end else begin
                            flit_sent_o <= 1'b1;
                            flit_byte_q <= 7'd0;
                            // Drain any already accepted flit before servicing PDS.
                            if (prefetch_valid_q) begin
                                active_flit_q  <= prefetch_flit_q;
                                active_valid_q <= 1'b1;
                                if (flit_accept) begin
                                    prefetch_flit_q  <= flit_i;
                                    prefetch_valid_q <= 1'b1;
                                end else begin
                                    prefetch_valid_q <= 1'b0;
                                end
                            end else if (flit_accept) begin
                                active_flit_q  <= flit_i;
                                active_valid_q <= 1'b1;
                            end else begin
                                active_valid_q <= 1'b0;
                                state_q        <= ST_IDLE;
                            end
                        end
                    end
                    ST_PDS_HEADER: begin
                        if (!header_byte_q)
                            header_byte_q <= 1'b1;
                        else
                            state_q <= (pad_remaining_q != 0) ? ST_PDS_PAD : ST_PDS_ZERO;
                    end
                    ST_PDS_PAD: begin
                        if (pad_remaining_q == 7'd1)
                            state_q <= ST_PDS_ZERO;
                        pad_remaining_q <= pad_remaining_q - 7'd1;
                    end
                    ST_PDS_ZERO: begin
                        if (zero_remaining_q == 9'd1) begin
                            zero_remaining_q <= '0;
                            state_q <= ST_IDLE;
                            pds_done_o <= 1'b1;
                        end else begin
                            zero_remaining_q <= zero_remaining_q - 9'd1;
                        end
                    end
                    default: state_q <= ST_IDLE;
                endcase
            end
        end
    end

`ifndef SYNTHESIS
    property p_stream_data_stable_when_stalled;
        @(posedge clk_i) disable iff (!rst_ni)
            rdi_valid_o && !rdi_ready_i |=> rdi_valid_o && $stable(rdi_data_o);
    endproperty
    assert property (p_stream_data_stable_when_stalled);
`endif
endmodule
