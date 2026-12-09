// CRC checker for a received logical 68B Format 2 flit.
module ucie_crc16_check (
    input logic [543:0] flit_i,
    output logic [15:0] crc_expected_o,
    output logic crc_ok_o
);
    logic [527:0] crc_message;
    assign crc_message = flit_i[527:0];
    ucie_crc16_gen u_crc_gen (.message_i(crc_message), .crc_o(crc_expected_o));
    assign crc_ok_o = (crc_expected_o == flit_i[543:528]);
endmodule
