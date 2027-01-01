"""Write a copy of a thin 64-bit Mach-O whose `__TEXT,__text` section does
not carry S_ATTR_PURE_INSTRUCTIONS.

    python3 -I clearpureinstructions.py <input> <output> [section]

The section is `__text` unless one is named.

The section still holds the same code and the same function starts. Found
by fuzzing on 2026-12-27: with the attribute clear, `llvm-objdump -d
--macho` given a `--section` for another code section prints `__text`
once more for each, so the listing repeats every instruction. swiftdc
built two blocks at one address from it and trapped on a duplicate key.
"""
import struct
import sys

LC_SEGMENT_64 = 0x19
S_ATTR_PURE_INSTRUCTIONS = 0x80000000


def main(source, destination, wanted=b"__text"):
    data = bytearray(open(source, "rb").read())
    magic, _, _, _, ncmds, _, _, _ = struct.unpack_from("<8I", data, 0)
    if magic != 0xFEEDFACF:
        sys.exit("clearpureinstructions: not a thin little-endian 64-bit Mach-O")
    offset, cleared = 32, 0
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<2I", data, offset)
        if cmd == LC_SEGMENT_64:
            nsects = struct.unpack_from("<I", data, offset + 64)[0]
            for index in range(nsects):
                section = offset + 72 + index * 80
                name = bytes(data[section:section + 16]).rstrip(b"\0")
                segment = bytes(data[section + 16:section + 32]).rstrip(b"\0")
                if (segment, name) == (b"__TEXT", wanted):
                    flags = struct.unpack_from("<I", data, section + 64)[0]
                    struct.pack_into("<I", data, section + 64, flags & ~S_ATTR_PURE_INSTRUCTIONS)
                    cleared += flags & S_ATTR_PURE_INSTRUCTIONS != 0
        offset += cmdsize
    # A copy with nothing changed would test nothing.
    if cleared != 1:
        sys.exit("clearpureinstructions: expected one __TEXT,%s with the attribute, found %d" % (wanted.decode(), cleared))
    open(destination, "wb").write(data)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], *[name.encode() for name in sys.argv[3:4]])
