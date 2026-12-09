// Phase-accurate 32-bit sideband receiver.
// Opcode[4:0] from Phase 0 determines optional data phases. CP and DP parity
// are checked. Local credit return is independent of header Cr.
module ucie_sideband_packet_rx (
    input logic clk_i, input logic rst_ni,
    input logic cfg_valid_i, output logic cfg_ready_o, input logic [31:0] cfg_data_i,
    output logic packet_valid_o, input logic packet_ready_i,
    output logic [63:0] packet_header_o, output logic [63:0] packet_data_o,
    output logic packet_has_data_o, output logic packet_data_32bit_o,
    output logic packet_parity_error_o, output logic packet_opcode_error_o,
    output logic rx_credit_return_o
);
    typedef enum logic [2:0] {ST_IDLE,ST_H1,ST_D0,ST_D1} state_t;
    state_t state_q;
    logic [63:0] header_q, data_q;
    logic has_data_q, data32_q, packet_valid_q;
    logic completion_q, opcode_error_q, consumes_local_credit_q;
    logic opcode_valid, opcode_data_present, opcode_data32;
    logic opcode_completion, consumes_local_credit;
    logic header_ok, data_ok, packet_ok;
    logic [63:0] unused_header_enc, unused_data_enc;

    ucie_sideband_opcode_decode u_opcode (
        .opcode_i(cfg_data_i[4:0]),.opcode_valid_o(opcode_valid),
        .data_present_o(opcode_data_present),.data_32bit_o(opcode_data32),
        .completion_o(opcode_completion),
        .consumes_local_credit_o(consumes_local_credit)
    );
    ucie_sideband_packet_codec u_check (
        .header_i(64'b0),.data_i(64'b0),.data_present_i(1'b0),.data_32bit_i(1'b0),
        .header_encoded_o(unused_header_enc),.data_encoded_o(unused_data_enc),
        .header_check_i(header_q),.data_check_i(data_q),
        .check_data_present_i(has_data_q),.check_data_32bit_i(data32_q),
        .header_parity_ok_o(header_ok),.data_parity_ok_o(data_ok),
        .packet_parity_ok_o(packet_ok)
    );

    assign cfg_ready_o=(state_q!=ST_IDLE) || !packet_valid_q || packet_ready_i;
    assign packet_valid_o=packet_valid_q;
    assign packet_header_o=header_q;
    assign packet_data_o=data_q;
    assign packet_has_data_o=has_data_q;
    assign packet_data_32bit_o=data32_q;
    assign rx_credit_return_o=packet_valid_q && packet_ready_i && consumes_local_credit_q;
    assign packet_parity_error_o=packet_valid_q && !packet_ok;
    assign packet_opcode_error_o=packet_valid_q && opcode_error_q;

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if(!rst_ni) begin
            state_q<=ST_IDLE;
            header_q<='0; data_q<='0;
            has_data_q<=1'b0; data32_q<=1'b0;
            packet_valid_q<=1'b0; completion_q<=1'b0;
            opcode_error_q<=1'b0; consumes_local_credit_q<=1'b0;
        end else begin
            if(packet_valid_q && packet_ready_i) begin
                packet_valid_q<=1'b0;
                state_q<=ST_IDLE;
            end
            if(cfg_valid_i && cfg_ready_o) begin
                case(state_q)
                    ST_IDLE: begin
                        header_q[31:0]<=cfg_data_i;
                        has_data_q<=opcode_valid && opcode_data_present;
                        data32_q<=opcode_valid && opcode_data32;
                        completion_q<=opcode_valid && opcode_completion;
                        opcode_error_q<=!opcode_valid;
                        consumes_local_credit_q<=opcode_valid && consumes_local_credit;
                        state_q<=ST_H1;
                    end
                    ST_H1: begin
                        header_q[63:32]<=cfg_data_i;
                        if(has_data_q) state_q<=ST_D0;
                        else begin state_q<=ST_IDLE; packet_valid_q<=1'b1; end
                    end
                    ST_D0: begin
                        data_q[31:0]<=cfg_data_i;
                        state_q<=ST_D1;
                    end
                    ST_D1: begin
                        data_q[63:32]<=data32_q ? 32'b0 : cfg_data_i;
                        state_q<=ST_IDLE;
                        packet_valid_q<=1'b1;
                    end
                    default: state_q<=ST_IDLE;
                endcase
            end
        end
    end
endmodule
