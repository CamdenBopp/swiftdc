import Foundation
import MachOKit
import MachOKitExtensions

extension MachOFile.DyldChainedFixups {
    /// The fixups of one segment, each with the file offset of its slot.
    ///
    /// Since MachOKit 0.57 a `DyldChainedFixupPointer.offset` counts in
    /// memory from the image's load address, as `segment_offset` does.
    /// Everything here reads and keys a slot by where it lies in the file,
    /// and the two part once a segment ends in zero fill. A pointer whose
    /// slot no segment's file bytes hold is left out: nothing can be read
    /// at it.
    func slots(
        of segment: DyldChainedStartsInSegment, in machO: MachOFile, at offsets: ChainedFixupSlotOffsets
    ) -> [(fileOffset: Int, pointer: DyldChainedFixupPointer)] {
        pointers(of: segment, in: machO).compactMap { pointer in
            offsets.fileOffset(of: pointer).map { ($0, pointer) }
        }
    }
}
