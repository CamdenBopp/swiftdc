import Foundation
import MachOKit
import ObjectiveC

/// How a standalone Mach-O's segments lie in memory and in its file.
///
/// This lived in our MachOKitExtensions fork until MachOKitExtensions 3.13,
/// which resolves relative pointers through segments itself but keeps its
/// own map `package`-scoped. swiftdc asks the map directly (an address for
/// a file offset, whether an address has file bytes), so it keeps its own.
///
/// A segment's distance from `__TEXT` need not be the same in both. One that
/// ends in zero fill (`vmsize` > `filesize`) takes up less of the file than of
/// memory, so the segments after it are stored closer to the header than they
/// load. A relative pointer's delta counts in memory: from a file offset, its
/// target is found through the pointer's own segment and the target's, and
/// `file offset + delta` is only right when those two slide alike.
struct MachOSegmentMap: Sendable {
    /// Where an address lies.
    enum Location: Equatable, Sendable {
        /// In file bytes: the file offset holding it, from the Mach-O header,
        /// and how many of the segment's file bytes follow.
        case file(offset: Int, available: Int)
        /// In a segment, in memory the loader fills with zeros: a section of a
        /// zero-fill type, or past the segment's file bytes. No byte of the
        /// file belongs to it.
        case zeroFill
        /// In no segment, or in more than one.
        case unmapped
    }

    private struct Segment: Sendable {
        let start: UInt64
        let end: UInt64
        /// The address where the segment's file bytes end.
        let fileEnd: UInt64
        let fileOffset: UInt64
    }

    private let segments: [Segment]
    private let zeroFill: [Range<UInt64>]

    init(machO: MachOFile) {
        segments = machO.segments.compactMap { segment in
            let start = UInt64(segment.virtualMemoryAddress)
            let size = UInt64(segment.virtualMemorySize)
            let (end, overflow) = start.addingReportingOverflow(size)
            guard !overflow, size > 0 else { return nil }
            return Segment(
                start: start,
                end: end,
                // A filesize past the vmsize maps no more than the vmsize.
                fileEnd: start + min(UInt64(segment.fileSize), size),
                fileOffset: UInt64(segment.fileOffset)
            )
        }
        zeroFill = machO.sections.compactMap { section in
            switch section.flags.type {
            case .zerofill?, .gb_zerofill?, .thread_local_zerofill?:
                let start = UInt64(section.address)
                let (end, overflow) = start.addingReportingOverflow(UInt64(section.size))
                return overflow ? nil : start ..< end
            default:
                return nil
            }
        }
    }

    func location(ofAddress address: UInt64) -> Location {
        var holding: Segment?
        for segment in segments where address >= segment.start && address < segment.end {
            // Two segments over one address: which bytes are meant is unknown.
            guard holding == nil else { return .unmapped }
            holding = segment
        }
        guard let segment = holding else { return .unmapped }
        guard address < segment.fileEnd, !zeroFill.contains(where: { $0.contains(address) }) else {
            return .zeroFill
        }
        let (offset, overflow) = segment.fileOffset.addingReportingOverflow(address - segment.start)
        guard !overflow, let fileOffset = Int(exactly: offset),
              let available = Int(exactly: segment.fileEnd - address) else {
            return .unmapped
        }
        return .file(offset: fileOffset, available: available)
    }

    /// The address of the byte at file offset `offset` from the Mach-O header,
    /// or `nil` when no segment's file bytes hold it, or more than one does.
    func address(ofFileOffset offset: Int) -> UInt64? {
        guard offset >= 0 else { return nil }
        let offset = UInt64(offset)
        var address: UInt64?
        for segment in segments
        where offset >= segment.fileOffset && offset - segment.fileOffset < segment.fileEnd - segment.start {
            guard address == nil else { return nil }
            address = segment.start + (offset - segment.fileOffset)
        }
        return address
    }

    /// The file offset `delta` bytes from file offset `offset` in memory, or
    /// `nil` when that lies in no file bytes. Never `offset + delta`: past a
    /// segment's file bytes, those are the bytes of an unrelated one.
    func fileOffset(_ offset: Int, advancedBy delta: Int) -> Int? {
        guard let place = address(ofFileOffset: offset) else { return nil }
        let (target, overflow) = delta >= 0
            ? place.addingReportingOverflow(delta.magnitude.asUInt64)
            : place.subtractingReportingOverflow(delta.magnitude.asUInt64)
        guard !overflow, case .file(let targetOffset, _) = location(ofAddress: target) else {
            return nil
        }
        return targetOffset
    }
}

private extension UInt {
    var asUInt64: UInt64 { UInt64(self) }
}

extension MachOFile {
    /// Holds the map behind one reference, so that reading it is one load.
    private final class SegmentMapBox: Sendable {
        let map: MachOSegmentMap
        init(_ map: MachOSegmentMap) { self.map = map }
    }

    // Only its address is used, and it is never written or freed.
    nonisolated(unsafe) private static let segmentMapKey = malloc(1)!

    /// This file's segments, read from its load commands once. Two threads
    /// may both build one, which is harmless: it is a pure function of the
    /// file's load commands, and the association is atomic.
    var segmentMap: MachOSegmentMap {
        if let box = objc_getAssociatedObject(self, Self.segmentMapKey) as? SegmentMapBox {
            return box.map
        }
        let box = SegmentMapBox(MachOSegmentMap(machO: self))
        objc_setAssociatedObject(self, Self.segmentMapKey, box, .OBJC_ASSOCIATION_RETAIN)
        return box.map
    }
}

extension MachOFile {
    /// The file offset of the bytes stored for `rawAddress`, or nil when the
    /// file stores none.
    ///
    /// MachOKit's `fileOffset(of:)` answers for an address anywhere in a
    /// segment's memory, so one past the segment's `filesize` comes back as
    /// the offset of whatever is stored after the segment. It also reads a
    /// value below `__TEXT` as its own file offset. Here an address past its
    /// segment's file bytes has no offset, and a value below `__TEXT` is a
    /// rebase target, which counts from the load address. (Our MachOKit fork
    /// changed `fileOffset(of:)` itself to this until MachOKit 0.57.)
    ///
    /// In a dyld cache image, offsets count as MachOKit has them.
    func storedFileOffset(of rawAddress: UInt64) -> UInt64? {
        guard !isLoadedFromDyldCache else { return fileOffset(of: rawAddress) }
        let stripped = stripPointerTags(of: rawAddress)
        let segments = self.segments
        var address = stripped
        if let text = segments.first(where: { $0.segmentName == SEG_TEXT }) {
            let loadAddress = UInt64(text.virtualMemoryAddress)
            if stripped < loadAddress {
                let (rebased, overflow) = stripped.addingReportingOverflow(loadAddress)
                if overflow { return nil }
                address = rebased
            }
        }
        for segment in segments {
            let start = UInt64(segment.virtualMemoryAddress)
            if start <= address, address - start < UInt64(segment.virtualMemorySize) {
                guard address - start < UInt64(segment.fileSize) else { return nil }
                return address - start + UInt64(segment.fileOffset)
            }
        }
        return nil
    }
}
