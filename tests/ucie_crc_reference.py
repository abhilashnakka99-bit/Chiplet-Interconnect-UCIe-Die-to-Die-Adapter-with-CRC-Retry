"""Independent bit-serial UCIe 1.1 CRC reference model (Section 3.7 subset).

Input is 66 bytes: two header bytes followed by 64 protocol-data bytes.
The CRC message is zero-extended to 128 bytes.
"""
from __future__ import annotations

def ucie_crc16(message_66: bytes) -> int:
    if len(message_66) != 66:
        raise ValueError(f"Expected 66 message bytes, got {len(message_66)}")
    crc = 0x0000
    for data_byte in message_66 + bytes(62):
        for bit_index in range(8):  # bit 0 first through bit 7
            feedback = ((crc >> 15) & 1) ^ ((data_byte >> bit_index) & 1)
            crc = (crc << 1) & 0xFFFF
            if feedback:
                crc ^= 0x8005
    return crc

def pack_68b_flit(header: bytes, payload: bytes) -> bytes:
    if len(header) != 2 or len(payload) != 64:
        raise ValueError("Format 2 message requires a 2-byte header and 64-byte payload")
    crc = ucie_crc16(header + payload)
    return header + payload + crc.to_bytes(2, "little")
