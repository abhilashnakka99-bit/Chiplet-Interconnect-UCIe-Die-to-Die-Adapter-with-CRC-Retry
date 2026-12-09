from __future__ import annotations
import random
import re
import unittest
from pathlib import Path
from ucie_crc_reference import ucie_crc16

ROOT = Path(__file__).resolve().parents[1]
RTL = ROOT / "rtl" / "ucie_crc16_gen.sv"

class UcieCrcReferenceTests(unittest.TestCase):
    def test_zero_message(self):
        self.assertEqual(ucie_crc16(bytes(66)), 0x0000)

    def test_sequential_message_reference_vector(self):
        self.assertEqual(ucie_crc16(bytes(range(66))), 0x88CD)

    def test_header_and_payload_reference_vector(self):
        self.assertEqual(ucie_crc16(bytes([0x40, 0x01]) + bytes(range(64))), 0xE721)

    def test_generated_parallel_masks_match_bit_serial_model(self):
        source = RTL.read_text(encoding="utf-8")
        masks = [int(value, 16) for value in re.findall(r"528'h([0-9a-fA-F]+)", source)]
        self.assertEqual(len(masks), 16)
        rng = random.Random(0x0C1E)
        vectors = [bytes(rng.randrange(256) for _ in range(66)) for _ in range(20)]
        vectors += [bytes(range(66)), bytes([0x40, 0x01]) + bytes(range(64)), bytes(66)]
        for data in vectors:
            value = int.from_bytes(data, "little")
            rtl_crc = 0
            for bit_index, mask in enumerate(masks):
                rtl_crc |= (((value & mask).bit_count() & 1) << bit_index)
            self.assertEqual(rtl_crc, ucie_crc16(data), f"Parallel RTL transform differs for {data.hex()}")

    def test_single_bit_corruption_changes_crc(self):
        base = bytearray(range(66))
        base_crc = ucie_crc16(bytes(base))
        for bit in range(528):
            changed = bytearray(base)
            changed[bit // 8] ^= 1 << (bit % 8)
            self.assertNotEqual(ucie_crc16(bytes(changed)), base_crc, f"Undetected single-bit error at {bit}")

if __name__ == "__main__":
    unittest.main(verbosity=2)
