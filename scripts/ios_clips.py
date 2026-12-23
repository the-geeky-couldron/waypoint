"""Repackage the recorded directions for iOS.

The recordings are Opus in an Ogg file. iOS plays Opus but does not open Ogg, so the same packets
are written into Apple's CAF container. Nothing is encoded again and the sound does not change.
"""

import json
from pathlib import Path
import struct


FRAMES_20MS = 960  # Opus always counts at 48 kHz.


def packets(ogg):
    """Every packet in an Ogg file with one stream, and the last page's position."""
    found, partial, index, position = [], b"", 0, 0
    while index < len(ogg):
        if ogg[index:index + 4] != b"OggS": raise ValueError("not an Ogg page")
        position = struct.unpack_from("<q", ogg, index + 6)[0]
        count = ogg[index + 26]
        sizes = ogg[index + 27:index + 27 + count]
        index += 27 + count
        for size in sizes:
            partial += ogg[index:index + size]
            index += size
            if size < 255:
                found.append(partial)
                partial = b""
    return found, position


def frames(packet):
    """How many frames an Opus packet holds, from its first bytes (RFC 6716, section 3.1)."""
    config, code = packet[0] >> 3, packet[0] & 3
    if config < 12: length = (480, 960, 1920, 2880)[config % 4]
    elif config < 16: length = (480, 960)[config % 2]
    else: length = (120, 240, 480, 960)[config % 4]
    return length * ((1, 2, 2)[code] if code < 3 else packet[1] & 63)


def variable(number):
    """CAF's packet sizes: seven bits a byte, highest first, with the top bit set until the last."""
    result = [number & 127]
    while number := number >> 7: result.insert(0, number & 127 | 128)
    return bytes(result)


def caf(ogg):
    (head, _, *audio), position = packets(ogg)
    if head[:8] != b"OpusHead": raise ValueError("not Opus")
    channels, skip = head[9], struct.unpack_from("<H", head, 10)[0]
    per_packet = {frames(packet) for packet in audio}
    if len(per_packet) != 1: raise ValueError("packets of different lengths")
    size = per_packet.pop()
    total = size * len(audio)
    valid = min(position, total) - skip
    chunk = lambda name, body: name + struct.pack(">q", len(body)) + body
    return (b"caff" + struct.pack(">HH", 1, 0)
            + chunk(b"desc", struct.pack(">d4sIIIII", 48000, b"opus", 0, 0, size, channels, 0))
            + chunk(b"pakt", struct.pack(">qqii", len(audio), valid, skip, total - skip - valid) + b"".join(variable(len(packet)) for packet in audio))
            + chunk(b"data", struct.pack(">I", 0) + b"".join(audio)))


def stage_clips(root, destination):
    """Writes voice/<world>/<clip>.caf and its manifest for every world with recordings."""
    count = 0
    for folder in sorted((Path(root) / "app/src/main/assets/voice").iterdir()):
        names = json.loads((folder / "manifest.json").read_text())
        target = Path(destination) / folder.name.lower()
        target.mkdir(parents=True)
        for name in names: (target / f"{name}.caf").write_bytes(caf((folder / f"{name}.ogg").read_bytes()))
        (target / "manifest.json").write_text(json.dumps(names))
        count += len(names)
    return count
