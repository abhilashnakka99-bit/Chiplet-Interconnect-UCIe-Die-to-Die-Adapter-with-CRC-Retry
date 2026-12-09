// Phase-accurate sideband packet TX over the 32-bit FDI/RDI cfg phase bus.
// Header is sent in Phase 0/1; optional data in Phase 2/3. CP/DP parity is
// inserted by the packet codec. Local credits cover requests/messages;
// completions bypass local credit consumption and Cr remains in the header.
module ucie_sideband_packet_tx #(
    parameter int INITIAL_CREDITS=4
) (
    input logic clk_i, input logic rst_ni,
    input logic request_valid_i, output logic request_ready_o,
    input logic [63:0] request_header_i, input logic [63:0] request_data_i,
    input logic request_data_present_i, input logic request_data_32bit_i,
    output logic cfg_valid_o, input logic cfg_ready_i,
    output logic [31:0] cfg_data_o, output logic cfg_last_o,
    output logic packet_done_o, input logic credit_return_i,
    output logic [5:0] credits_available_o,
    output logic credit_error_o, output logic opcode_error_o
);
    typedef enum logic [2:0] {ST_IDLE,ST_HDR_LO,ST_HDR_HI,ST_DATA_LO,ST_DATA_HI} state_t;
    state_t state_q;
    logic [63:0] header_encoded, data_encoded, header_q, data_q;
    logic opcode_valid, opcode_data_present, opcode_data32;
    logic opcode_completion, consumes_local_credit;
    logic credit_available, credit_underflow, credit_overflow, credit_consume;
    logic data_present_q, data32_q, completion_q, metadata_mismatch;

    ucie_sideband_opcode_decode u_opcode (
        .opcode_i(request_header_i[4:0]), .opcode_valid_o(opcode_valid),
        .data_present_o(opcode_data_present), .data_32bit_o(opcode_data32),
        .completion_o(opcode_completion),
        .consumes_local_credit_o(consumes_local_credit)
    );
    ucie_sideband_packet_codec u_codec (
        .header_i({2'b00,request_header_i[61:0]}),
        .data_i(request_data_i),
        .data_present_i(opcode_data_present), .data_32bit_i(opcode_data32),
        .header_encoded_o(header_encoded), .data_encoded_o(data_encoded),
        .header_check_i(64'b0), .data_check_i(64'b0),
        .check_data_present_i(1'b0), .check_data_32bit_i(1'b0),
        .header_parity_ok_o(), .data_parity_ok_o(), .packet_parity_ok_o()
    );

    ucie_sideband_credit_ctrl #(.INITIAL_CREDITS(INITIAL_CREDITS)) u_credit (
        .clk_i,.rst_ni,.tx_consume_i(credit_consume),.credit_return_i,
        .credit_available_o(credit_available),.credit_count_o(credits_available_o),
        .credit_underflow_o(credit_underflow),.credit_overflow_o(credit_overflow)
    );

    assign metadata_mismatch=(request_data_present_i!=opcode_data_present) ||
                             (request_data_32bit_i!=opcode_data32);
    assign request_ready_o=(state_q==ST_IDLE) && opcode_valid &&
                            !metadata_mismatch &&
                            (opcode_completion || credit_available);
    assign credit_consume=request_valid_i && request_ready_o && consumes_local_credit;
    assign cfg_valid_o=(state_q!=ST_IDLE);
    assign cfg_last_o=(state_q==ST_HDR_HI && !data_present_q) || (state_q==ST_DATA_HI);
    assign credit_error_o=credit_underflow || credit_overflow;
    assign opcode_error_o=request_valid_i && (state_q==ST_IDLE) &&
                           (!opcode_valid || metadata_mismatch);

    always_comb begin
        cfg_data_o=32'b0;
        case(state_q)
            ST_HDR_LO: cfg_data_o=header_q[31:0];
            ST_HDR_HI: cfg_data_o=header_q[63:32];
            ST_DATA_LO: cfg_data_o=data_q[31:0];
            ST_DATA_HI: cfg_data_o=data_q[63:32];
            default: cfg_data_o=32'b0;
        endcase
    end

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if(!rst_ni) begin
            state_q<=ST_IDLE; header_q<='0; data_q<='0;
            data_present_q<=1'b0; data32_q<=1'b0; completion_q<=1'b0;
            packet_done_o<=1'b0;
        end else begin
            packet_done_o<=1'b0;
            if(state_q==ST_IDLE && request_valid_i && request_ready_o) begin
                header_q<=header_encoded; data_q<=data_encoded;
                data_present_q<=opcode_data_present;
                data32_q<=opcode_data32;
                completion_q<=opcode_completion;
                state_q<=ST_HDR_LO;
            end else if(cfg_valid_o && cfg_ready_i) begin
                case(state_q)
                    ST_HDR_LO: state_q<=ST_HDR_HI;
                    ST_HDR_HI: begin
                        if(data_present_q) state_q<=ST_DATA_LO;
                        else begin state_q<=ST_IDLE; packet_done_o<=1'b1; end
                    end
                    ST_DATA_LO: state_q<=ST_DATA_HI;
                    ST_DATA_HI: begin state_q<=ST_IDLE; packet_done_o<=1'b1; end
                    default: state_q<=ST_IDLE;
                endcase
            end
        end
    end
endmodule
