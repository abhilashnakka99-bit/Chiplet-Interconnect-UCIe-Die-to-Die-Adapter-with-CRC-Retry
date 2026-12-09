// UCIe 1.1 sideband opcode decoder (Phase-0 Opcode[4:0]).
module ucie_sideband_opcode_decode (
    input  logic [4:0] opcode_i,
    output logic       opcode_valid_o,
    output logic       data_present_o,
    output logic       data_32bit_o,
    output logic       completion_o,
    output logic       consumes_local_credit_o
);
    always_comb begin
        opcode_valid_o=1'b1;
        data_present_o=1'b0;
        data_32bit_o=1'b0;
        completion_o=1'b0;
        consumes_local_credit_o=1'b1;
        case(opcode_i)
            5'b00000: begin end                         // 32-bit MemRd
            5'b00001: begin data_present_o=1'b1; data_32bit_o=1'b1; end // 32-bit MemWr
            5'b00100: begin end                         // 32-bit CfgRd
            5'b00101: begin data_present_o=1'b1; data_32bit_o=1'b1; end // 32-bit CfgWr
            5'b01000: begin end                         // 64-bit MemRd
            5'b01001: begin data_present_o=1'b1; end    // 64-bit MemWr
            5'b01100: begin end                         // 64-bit CfgRd
            5'b01101: begin data_present_o=1'b1; end    // 64-bit CfgWr
            5'b10000: begin completion_o=1'b1; consumes_local_credit_o=1'b0; end
            5'b10001: begin data_present_o=1'b1; data_32bit_o=1'b1;
                           completion_o=1'b1; consumes_local_credit_o=1'b0; end
            5'b10010: begin end                         // Message without data
            5'b11001: begin data_present_o=1'b1; completion_o=1'b1;
                           consumes_local_credit_o=1'b0; end
            5'b11011: begin data_present_o=1'b1; end    // Message with 64-bit data
            default: opcode_valid_o=1'b0;
        endcase
    end
endmodule
