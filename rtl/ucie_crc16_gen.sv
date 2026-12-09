// UCIe 1.1 CRC-16 parallel encoder for a 68B Format 2 message.
// Input is 66 bytes: header (2B) + protocol data (64B), Byte 0 at [7:0].
// CRC message is 128B: bytes 66..127 are zero-extended. Init=0000h.
// Polynomial x^16+x^15+x^2+1 (0x8005); consume each byte bit 0..7.
// The equations are a parallel XOR transform of the documented LFSR recurrence.
module ucie_crc16_gen (input logic [527:0] message_i, output logic [15:0] crc_o);
    assign crc_o[0]  = ^(message_i & 528'hff03fdf7f3cfd75f0c3dd7730cd5d50301f5fbc3e777acce155b8026ff29fd0bf1c7db6f249d24b1245926292b0905c9e34bb446466a6a8280f0fdddf333d557000d);
    assign crc_o[1]  = ^(message_i & 528'hff81fefbf9e7ebaf861eebb9866aea8180fafde1f3bbd6670aadc0137f94fe85f8e3edb7924e9258922c9314958482e4f1a5da232335354140787eeef999eaab8006);
    assign crc_o[2]  = ^(message_i & 528'h80c3028a0f3c2288cf32a2afcfe0a043c18885331eaa47fd900d602f40e382490db62db4edba6d9d6d4f6fa361cb44bb9b995957d7f0f02220ccc2aa8fff2002c00e);
    assign crc_o[3]  = ^(message_i & 528'h40618145079e114467995157e7f05021e0c442998f5523fec806b017a071c12486db16da76dd36ceb6a7b7d1b0e5a25dcdccacabebf878111066615547ff90016007);
    assign crc_o[4]  = ^(message_i & 528'h2030c0a283cf08a233cca8abf3f82810f062214cc7aa91ff6403580bd038e092436d8b6d3b6e9b675b53dbe8d872d12ee6e65655f5fc3c08883330aaa3ffc800b003);
    assign crc_o[5]  = ^(message_i & 528'h1018605141e7845119e65455f9fc1408783110a663d548ffb201ac05e81c704921b6c5b69db74db3ada9edf46c39689773732b2afafe1e044419985551ffe4005801);
    assign crc_o[6]  = ^(message_i & 528'h080c3028a0f3c2288cf32a2afcfe0a043c18885331eaa47fd900d602f40e382490db62db4edba6d9d6d4f6fa361cb44bb9b995957d7f0f02220ccc2aa8fff2002c00);
    assign crc_o[7]  = ^(message_i & 528'h040618145079e114467995157e7f05021e0c442998f5523fec806b017a071c12486db16da76dd36ceb6a7b7d1b0e5a25dcdccacabebf878111066615547ff9001600);
    assign crc_o[8]  = ^(message_i & 528'h82030c0a283cf08a233cca8abf3f82810f062214cc7aa91ff6403580bd038e092436d8b6d3b6e9b675b53dbe8d872d12ee6e65655f5fc3c08883330aaa3ffc800b00);
    assign crc_o[9]  = ^(message_i & 528'h41018605141e7845119e65455f9fc1408783110a663d548ffb201ac05e81c704921b6c5b69db74db3ada9edf46c39689773732b2afafe1e044419985551ffe400580);
    assign crc_o[10] = ^(message_i & 528'h2080c3028a0f3c2288cf32a2afcfe0a043c18885331eaa47fd900d602f40e382490db62db4edba6d9d6d4f6fa361cb44bb9b995957d7f0f02220ccc2aa8fff2002c0);
    assign crc_o[11] = ^(message_i & 528'h1040618145079e114467995157e7f05021e0c442998f5523fec806b017a071c12486db16da76dd36ceb6a7b7d1b0e5a25dcdccacabebf878111066615547ff900160);
    assign crc_o[12] = ^(message_i & 528'h082030c0a283cf08a233cca8abf3f82810f062214cc7aa91ff6403580bd038e092436d8b6d3b6e9b675b53dbe8d872d12ee6e65655f5fc3c08883330aaa3ffc800b0);
    assign crc_o[13] = ^(message_i & 528'h041018605141e7845119e65455f9fc1408783110a663d548ffb201ac05e81c704921b6c5b69db74db3ada9edf46c39689773732b2afafe1e044419985551ffe40058);
    assign crc_o[14] = ^(message_i & 528'h02080c3028a0f3c2288cf32a2afcfe0a043c18885331eaa47fd900d602f40e382490db62db4edba6d9d6d4f6fa361cb44bb9b995957d7f0f02220ccc2aa8fff2002c);
    assign crc_o[15] = ^(message_i & 528'hfe07fbefe79faebe187baee619abaa0603ebf787ceef599c2ab7004dfe53fa17e38fb6de493a496248b24c5256120b93c697688c8cd4d50501e1fbbbe667aaae001b);
endmodule
