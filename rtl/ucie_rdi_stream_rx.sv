// Format-2 byte-stream receiver with explicit and implicit PDS handling.
// PDS is recognized by the UCIe retry-enabled any-two-of-four signature.
// Only Protocol Layer (Protocol ID 01b) flits pass to the CRC/FDI path.
module ucie_rdi_stream_rx (
    input logic clk_i, input logic rst_ni,
    input logic rdi_valid_i, output logic rdi_ready_o, input logic [7:0] rdi_data_i,
    input logic retry_enabled_i, input logic [7:0] next_rx_seq_i,
    input logic implicit_pds_i,
    output logic flit_valid_o, input logic flit_ready_i, output logic [543:0] flit_o,
    output logic pds_seen_o, output logic [7:0] stream_pos_mod256_o,
    output logic framing_error_o
);
    typedef enum logic [2:0] {ST_HDR0,ST_HDR1,ST_BODY,ST_PDS_PAD,ST_PDS_ZERO} state_t;
    state_t state_q;
    logic [543:0] flit_q, flit_out_q;
    logic [6:0] byte_index_q;
    logic [7:0] header0_q, stream_pos_q;
    logic [6:0] pad_remaining_q;
    logic [8:0] zero_remaining_q;
    logic flit_valid_q;
    logic [2:0] match_count;
    logic c1,c2,c3,c4,pds_match;
    logic [7:0] expected_pds_seq, pos_after_marker, pad_calc, pos_after_pad;
    logic [7:0] implicit_pad_calc, implicit_pos_after_pad;
    logic [8:0] zero_calc, implicit_zero_calc;
    logic byte_fire;

    assign expected_pds_seq=~(next_rx_seq_i-8'd1);
    assign flit_valid_o=flit_valid_q;
    assign flit_o=flit_out_q;
    assign stream_pos_mod256_o=stream_pos_q;
    // When an implicit PDS event starts a new stream epoch, do not
    // acknowledge an incoming byte on that same edge; the byte belongs to
    // the new fill region and must be presented again after the state reset.
    assign rdi_ready_o=!implicit_pds_i && (!flit_valid_q || flit_ready_i);
    assign byte_fire=rdi_valid_i && rdi_ready_o;

    always_comb begin
        c1=header0_q[4];
        c2=rdi_data_i[7];
        c3=rdi_data_i[6];
        c4=(rdi_data_i[5:4]==2'b00) &&
           ({header0_q[3:0],rdi_data_i[3:0]}==expected_pds_seq);
        match_count={2'b00,c1}+{2'b00,c2}+{2'b00,c3}+{2'b00,c4};
        pds_match=(state_q==ST_HDR1) &&
                  (retry_enabled_i ? (match_count>=3'd2) : (c1 && c2));

        pos_after_marker=stream_pos_q+8'd1;
        pad_calc=(8'd64-(pos_after_marker&8'h3f))&8'h3f;
        pos_after_pad=pos_after_marker+pad_calc;
        zero_calc=9'd128+
                  ((9'd256-(({1'b0,pos_after_pad}+9'd128)&9'h0ff))&9'h0ff);

        implicit_pad_calc=(8'd64-(stream_pos_q&8'h3f))&8'h3f;
        implicit_pos_after_pad=stream_pos_q+implicit_pad_calc;
        implicit_zero_calc=9'd128+
                  ((9'd256-(({1'b0,implicit_pos_after_pad}+9'd128)&9'h0ff))&9'h0ff);
    end

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if(!rst_ni) begin
            state_q<=ST_HDR0; flit_q<='0; flit_out_q<='0;
            byte_index_q<='0; header0_q<='0; stream_pos_q<='0;
            pad_remaining_q<='0; zero_remaining_q<='0;
            flit_valid_q<=1'b0; pds_seen_o<=1'b0; framing_error_o<=1'b0;
        end else begin
            pds_seen_o<=1'b0;
            framing_error_o<=1'b0;
            if(flit_valid_q && flit_ready_i)
                flit_valid_q<=1'b0;

            if(implicit_pds_i) begin
                // Implicit PDS after retry/retrain: no token, only zero fill.
                pad_remaining_q<=implicit_pad_calc[6:0];
                zero_remaining_q<=implicit_zero_calc;
                byte_index_q<='0;
                state_q<=(implicit_pad_calc!=0) ? ST_PDS_PAD : ST_PDS_ZERO;
            end else if(byte_fire) begin
                stream_pos_q<=stream_pos_q+8'd1;
                case(state_q)
                    ST_HDR0: begin
                        header0_q<=rdi_data_i;
                        flit_q[7:0]<=rdi_data_i;
                        state_q<=ST_HDR1;
                    end
                    ST_HDR1: begin
                        if(pds_match) begin
                            pds_seen_o<=1'b1;
                            pad_remaining_q<=pad_calc[6:0];
                            zero_remaining_q<=zero_calc;
                            state_q<=(pad_calc!=0) ? ST_PDS_PAD : ST_PDS_ZERO;
                        end else begin
                            flit_q[15:8]<=rdi_data_i;
                            byte_index_q<=7'd2;
                            state_q<=ST_BODY;
                        end
                    end
                    ST_BODY: begin
                        flit_q[byte_index_q*8 +: 8]<=rdi_data_i;
                        if(byte_index_q==7'd67) begin
                            if(flit_q[7:6]==2'b01) begin
                                flit_out_q<=flit_q;
                                flit_out_q[543:536]<=rdi_data_i;
                                flit_valid_q<=1'b1;
                            end else if(flit_q[7:6]==2'b00) begin
                                // Adapter-managed NOP/idle flits are consumed internally.
                            end else begin
                                framing_error_o<=1'b1;
                            end
                            state_q<=ST_HDR0;
                            byte_index_q<='0;
                        end else begin
                            byte_index_q<=byte_index_q+7'd1;
                        end
                    end
                    ST_PDS_PAD: begin
                        if(rdi_data_i!=8'h00) framing_error_o<=1'b1;
                        if(pad_remaining_q==7'd1) begin
                            pad_remaining_q<='0;
                            state_q<=ST_PDS_ZERO;
                        end else pad_remaining_q<=pad_remaining_q-7'd1;
                    end
                    ST_PDS_ZERO: begin
                        if(rdi_data_i!=8'h00) framing_error_o<=1'b1;
                        if(zero_remaining_q==9'd1) begin
                            zero_remaining_q<='0;
                            state_q<=ST_HDR0;
                        end else zero_remaining_q<=zero_remaining_q-9'd1;
                    end
                    default: state_q<=ST_HDR0;
                endcase
            end
        end
    end
endmodule
