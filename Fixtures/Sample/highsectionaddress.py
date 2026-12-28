"""Write a copy of a thin 64-bit Mach-O whose `__TEXT,__stubs` section is
at an address with its top bit set, and carries every attribute flag.

    python3 -I highsectionaddress.py <input> <output>

Found by fuzzing on 2026-12-27: MachOKit reads a section's address as an
`Int`, so one at or above 2^63 trapped the first reader of it ("Not enough
bits to represent the passed value") in the listing, both pseudocode
views and xrefs. No image is mapped there: it must be refused as
malformed. The attribute byte is part of the reduction: with the
section's own attributes the preflight already refused the image for a
section outside its segment, and with all of them set (S_ATTR_DEBUG among
them) that check does not apply.
"""
import struct
import sys

LC_SEGMENT_64 = 0x19


def main(source, destination):
    data = bytearray(open(source, "rb").read())
    magic, _, _, _, ncmds, _, _, _ = struct.unpack_from("<8I", data, 0)
    if magic != 0xFEEDFACF:
        sys.exit("highsectionaddress: not a thin little-endian 64-bit Mach-O")
    offset, moved = 32, 0
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<2I", data, offset)
        if cmd == LC_SEGMENT_64:
            nsects = struct.unpack_from("<I", data, offset + 64)[0]
            for index in range(nsects):
                section = offset + 72 + index * 80
                name = bytes(data[section:section + 16]).rstrip(b"\0")
                segment = bytes(data[section + 16:section + 32]).rstrip(b"\0")
                if (segment, name) == (b"__TEXT", b"__stubs"):
                    address = struct.unpack_from("<Q", data, section + 32)[0]
                    struct.pack_into("<Q", data, section + 32, address | (1 << 63))
                    flags = struct.unpack_from("<I", data, section + 64)[0]
                    struct.pack_into("<I", data, section + 64, flags | 0xFF000000)
                    moved += 1
        offset += cmdsize
    # A copy with nothing changed would test nothing.
    if moved != 1:
        sys.exit("highsectionaddress: expected one __TEXT,__stubs, found %d" % moved)
    open(destination, "wb").write(data)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
