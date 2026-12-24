import json
from pathlib import Path
import struct
import tempfile
import unittest

from ios_clips import caf, frames, packets, stage_clips, variable

ROOT = Path(__file__).resolve().parents[1]
VOICE = ROOT / "app/src/main/assets/voice/LOS_SANTOS"


def chunks(data):
    found, index = {}, 8
    while index < len(data):
        size = struct.unpack_from(">q", data, index + 4)[0]
        found[data[index:index + 4]] = data[index + 12:index + 12 + size]
        index += 12 + size
    return found


class IOSClipsTests(unittest.TestCase):
    def test_every_recording_keeps_its_packets_and_length(self):
        with tempfile.TemporaryDirectory() as folder:
            names = json.loads((VOICE / "manifest.json").read_text())
            self.assertEqual(stage_clips(ROOT, folder), len(names))
            self.assertEqual(json.loads((Path(folder) / "los_santos/manifest.json").read_text()), names)
            for name in names:
                (head, _, *audio), position = packets((VOICE / f"{name}.ogg").read_bytes())
                data = (Path(folder) / f"los_santos/{name}.caf").read_bytes()
                self.assertEqual(data[:8], b"caff\0\1\0\0")
                parts = chunks(data)
                rate, codec, _, _, size, channels, _ = struct.unpack(">d4sIIIII", parts[b"desc"])
                self.assertEqual((rate, codec, channels), (48000, b"opus", head[9]))
                self.assertEqual(parts[b"data"][4:], b"".join(audio))
                count, valid, skip, rest = struct.unpack_from(">qqii", parts[b"pakt"])
                self.assertEqual((count, valid + skip + rest), (len(audio), size * len(audio)))
                self.assertEqual(skip + valid, min(position, size * count))
                self.assertGreaterEqual(rest, 0)

    def test_reads_opus_lengths_and_writes_packet_sizes(self):
        self.assertEqual([frames(bytes(p)) for p in ([0x78], [0x48], [0x79], [0x7B, 3], [0xF8])], [960, 960, 1920, 2880, 960])
        self.assertEqual([variable(n) for n in (0, 127, 128, 300)], [b"\0", b"\x7f", b"\x81\0", b"\x82\x2c"])

    def test_refuses_other_files(self):
        with self.assertRaises(ValueError): caf(b"RIFF" + bytes(60))


if __name__ == "__main__": unittest.main()
