import Foundation
import MachOKit
@_spi(Internals) import MachOSymbols
@_spi(Internals) import SwiftInspection

/// A human-readable error surfaced to the CLI.
public struct BinaryLoadError: Error, CustomStringConvertible {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

/// Loads a `MachOFile` from a path, transparently selecting a slice out of a
/// fat/universal binary.
public enum BinaryLoader {
    /// Load a single-architecture Mach-O.
    ///
    /// - Parameters:
    ///   - path: Filesystem path to a Mach-O or fat binary.
    ///   - architecture: The slice to select ("arm64", "arm64e", "x86_64"). A
    ///     thin binary must be that architecture.
    ///   - allowingWideAddresses: Accept a segment whose address or size is at
    ///     or above 2^63 (`requireSignedAddresses`), for a reader that never
    ///     does address arithmetic on it.
    public static func load(
        path: String, architecture: String? = nil, allowingWideAddresses: Bool = false
    ) throws -> MachOFile {
        let path = try followingSymlinks(path)
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw BinaryLoadError("File not found: \(path)")
        }

        // MachOKit traps (`try!`, `precondition`) rather than throwing on
        // malformed input, and a trap in a dependency cannot be caught — so the
        // structure has to be checked before it is handed over. See
        // MachOPreflight.
        try MachOPreflight.validate(url: url)
        try requireRoomForCacheProbe(path: path)

        let file: File
        do {
            file = try MachOKit.loadFromFile(url: url)
        } catch {
            throw BinaryLoadError("Not a Mach-O file: \(path) (\(error))")
        }

        switch file {
        case .machO(let loaded):
            try requireArchitecture(architecture, of: loaded)
            let machO = try withOwnIdentity(loaded, url: url)
            if !allowingWideAddresses { try requireSignedAddresses(machO) }
            forgetCachedImage(machO)
            return machO

        case .fat(let fat):
            let slices = try fat.machOFiles()
            guard !slices.isEmpty else {
                throw BinaryLoadError("Fat binary contains no Mach-O slices")
            }
            let available = slices.map(archName).joined(separator: ", ")
            guard let architecture else {
                throw BinaryLoadError(
                    "Fat binary — pass --arch to choose a slice. Available: \(available)"
                )
            }
            guard let match = slices.first(where: { archName($0) == architecture }) else {
                throw BinaryLoadError(
                    "Architecture '\(architecture)' not found. Available: \(available)"
                )
            }
            if !allowingWideAddresses { try requireSignedAddresses(match) }
            forgetCachedImage(match)
            return match
        }
    }

    /// The file `path` names, past any symbolic link in its last component.
    /// The boundary for every input: `attributesOfItem` measures a link rather
    /// than its target, and a bundle is recognized by its name, so a link to
    /// a dylib read as a 7-byte file and a link to an app as a plain directory.
    /// A link in an earlier component needs nothing, the system follows it, so
    /// a path with no link at the end keeps the spelling the user gave it.
    /// `realpath` is the loop guard: it fails with ELOOP past the kernel's
    /// limit on links. A trailing slash goes first, because `lstat` follows a
    /// link through one and a bundle's name has none.
    static func followingSymlinks(_ path: String) throws -> String {
        var trimmed = path
        while trimmed.count > 1, trimmed.hasSuffix("/") { trimmed.removeLast() }
        var info = stat()
        guard lstat(trimmed, &info) == 0 else {
            if errno == ELOOP { throw BinaryLoadError("\(path) is a symbolic link loop.") }
            return trimmed
        }
        guard info.st_mode & S_IFMT == S_IFLNK else { return trimmed }
        guard let resolved = realpath(trimmed, nil) else {
            switch errno {
            case ELOOP:
                throw BinaryLoadError("\(path) is a symbolic link loop.")
            case ENOENT:
                let target = (try? FileManager.default.destinationOfSymbolicLink(atPath: trimmed)) ?? "?"
                throw BinaryLoadError("\(path) is a dangling symbolic link to \(target).")
            case let code:
                throw BinaryLoadError("Cannot follow the symbolic link \(path): \(String(cString: strerror(code)))")
            }
        }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Fails when `--arch` names anything but the one architecture a thin
    /// file or a cache image has, in the words a fat file's miss uses. It was
    /// ignored: `--arch ppc` on an arm64 dylib printed arm64 output, exit 0.
    static func requireArchitecture(_ architecture: String?, of machO: MachOFile) throws {
        guard let architecture, architecture != archName(machO) else { return }
        throw BinaryLoadError("Architecture '\(architecture)' not found. Available: \(archName(machO))")
    }

    /// The same file, named by its own path instead of its install name.
    /// MachOSwiftSection keys its per-image caches by `imagePath` and
    /// `LC_UUID`, and a stripped copy keeps both, so in one process the copy
    /// read whatever the original last put there: after a disassembly of
    /// libLocalTypesPair.dylib, a dump of the stripped copy loaded before it
    /// printed `struct Local #1 in LocalTypes.Outer.make()`, a name only the
    /// original's symbols record. Keyed by path, two files never share an
    /// entry, whatever order they are used in. A fat slice keeps its install
    /// name: MachOKit has no public way to name one.
    static func withOwnIdentity(_ machO: MachOFile, url: URL) throws -> MachOFile {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        guard machO.imagePath != path else { return machO }
        return try MachOFile(url: url, imagePath: path, headerStartOffsetInCache: 0)
    }

    /// MachOSwiftSection keys its per-image caches by a file's install name
    /// and `LC_UUID` (MachOKitExtensions `MachOTargetIdentifier.uuidFile`),
    /// which a stripped copy keeps. Since 0.23 it names a local type from the
    /// `_symbolic` symbols in the symbol index, so in one process the copy
    /// loaded second read its original's symbols: libLocalTypes.stripped
    /// printed `Local #1 in LocalTypes.Outer.make()`, a name nothing in it
    /// records. A file starts from an empty symbol index and demangle memo.
    /// Two such files alive at once still share them. Only a file with
    /// Swift metadata has any: the key reads `MachOFile.cache`, whose
    /// `DyldCache.init` traps (`try!`, MachOKit DyldCache.swift:87) on a file
    /// shorter than a cache header, such as a bare object header.
    static func forgetCachedImage(_ machO: MachOFile) {
        guard machO.sections.contains(where: { $0.sectionName.hasPrefix("__swift5_") }) else { return }
        SymbolIndexStore.shared.remove(for: machO)
        SymbolicDemangler.removeCache(for: machO)
    }

    /// Fails on a file shorter than a dyld shared cache header (568 bytes).
    /// MachOKit's `MachOFile.fileOffset(of:)` asks `cache` whether a
    /// standalone file is a cache, and `DyldCache.init` reads that header with
    /// `try!` (DyldCache.swift:87), so the first address a command resolved
    /// in such a file trapped: `disasm`, `interface`, `objc` and `analyze` on
    /// `abi_source_aliased.o` (424 bytes, one `__text`). `dump` and `layout`
    /// got through only because that file has no Swift section to read; one
    /// that had would trap them too, so every command refuses it.
    static func requireRoomForCacheProbe(path: String) throws {
        let header = MemoryLayout<DyldCacheHeader.Layout>.size
        guard let size = try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int else { throw BinaryLoadError("Cannot read the size of \(path)") }
        if size < header {
            throw BinaryLoadError(
                "\(path) is \(size) bytes, shorter than a dyld shared cache header (\(header) bytes). "
                + "MachOKit reads one, and traps, the first time it resolves an address in a standalone file, "
                + "so swiftdc does not open it."
            )
        }
    }

    /// Fails when a segment's address or size is at or above 2^63. MachOKit
    /// converts both to `Int` with a trapping `numericCast` wherever it
    /// computes a file offset or a section range, so `disasm`, `objc`,
    /// `layout`, `interface`, `xrefs` and `analyze` died with SIGTRAP on a
    /// segment `vmsize` set to 2^63 and on a real arm64e kernel, whose
    /// `__TEXT` is at 0xfffffe0007004000. The preflight lets them through:
    /// its containment check adds address and size with wrapping, and
    /// `__LINKEDIT` has no sections to check. `dump` and `swift-version`
    /// read such an image without that arithmetic, so they opt out.
    public static func requireSignedAddresses(_ machO: MachOFile) throws {
        if let wide = wideSegment(of: machO) {
            throw BinaryLoadError(
                "Segment \(wide.name) has a virtual \(wide.field) of 0x\(String(wide.value, radix: 16)), "
                + "at or above 2^63: past the signed 64-bit addresses swiftdc computes with. "
                + "`dump` and `swift-version` can still read this image."
            )
        }
        // A section's too: MachOKit narrows `Section64.address` the same
        // way, and a `__stubs` section moved above 2^63 inside a segment
        // that was not trapped the listing, both pseudocode views and
        // xrefs (found by fuzzing, 2026-12-27). Its range must also end
        // below 2^63, since readers add the size to the address.
        if let wide = wideSection(of: machO) {
            throw BinaryLoadError(
                "Section \(wide.name) is at 0x\(String(wide.address, radix: 16)) for 0x\(String(wide.size, radix: 16)) "
                + "bytes, at or above 2^63: past the signed 64-bit addresses swiftdc computes with."
            )
        }
    }

    /// `dump` reads such an image's load commands, but not its Swift metadata:
    /// that resolves through chained fixups and the symbol table, which live
    /// in `__LINKEDIT`, and MachOKit narrows the segment address to reach them
    /// with a trapping `numericCast`.
    public static func requireReadableSwiftMetadata(_ machO: MachOFile) throws {
        guard machO.sections.contains(where: { $0.sectionName.hasPrefix("__swift5_") }),
              let wide = wideSegment(of: machO)
        else { return }
        throw BinaryLoadError(
            "Segment \(wide.name) has a virtual \(wide.field) of 0x\(String(wide.value, radix: 16)), "
            + "at or above 2^63, and the image holds Swift metadata, which cannot be read past that address."
        )
    }

    private static func wideSegment(of machO: MachOFile) -> (name: String, field: String, value: UInt64)? {
        for segment in machO.loadCommands.infos(of: LoadCommand.segment64) {
            for (field, value) in [("address", segment.layout.vmaddr), ("size", segment.layout.vmsize)]
            where value >= 1 << 63 {
                return (segment.segmentName, field, value)
            }
        }
        return nil
    }

    /// The first 64-bit section whose address range does not end below
    /// 2^63.
    private static func wideSection(of machO: MachOFile) -> (name: String, address: UInt64, size: UInt64)? {
        let highest = UInt64(Int.max)
        for segment in machO.loadCommands.infos(of: LoadCommand.segment64) {
            for section in segment.sections(in: machO) {
                let address = section.layout.addr, size = section.layout.size
                if address > highest || size > highest - address {
                    return ("\(segment.segmentName),\(section.sectionName)", address, size)
                }
            }
        }
        return nil
    }

    /// Best-effort architecture name for a thin Mach-O slice.
    public static func archName(_ machO: MachOFile) -> String {
        let cpu = machO.header.cpu
        guard let type = cpu.type else { return "unknown" }
        switch type {
        case .arm64:
            // By the raw subtype, capability bits masked, with lipo's and
            // llvm-objdump's names: MachOKit does not know ARM64E_X1 (12),
            // which then read as "arm64", so `--arch arm64` chose Terminal's
            // arm64e.x1 slice and llvm-objdump, which has no arm64 slice to
            // give, listed nothing.
            switch UInt32(bitPattern: cpu.subtypeRawValue) & 0x00ff_ffff {
            case 0: return "arm64"
            case 1: return "arm64v8"
            case 2: return "arm64e"
            case 12: return "arm64e.x1"
            case let subtype: return "arm64 (subtype \(subtype))"
            }
        case .x86_64:
            return "x86_64"
        default:
            return "\(type)"
        }
    }
}

// MARK: - dyld shared cache

extension BinaryLoader {
    /// Selects a single image inside a dyld shared cache.
    public enum ImageSelector: Sendable {
        /// Match by the binary's file name without extension, e.g. `Foundation`
        /// for `/System/Library/Frameworks/Foundation.framework/Foundation`.
        case name(String)
        /// Match by the full install path recorded in the cache.
        case path(String)
    }

    /// Unified entry point for the CLI: load a standalone Mach-O, or extract an
    /// image from a dyld shared cache when `image` / `imagePath` is given.
    ///
    /// On modern macOS/iOS the system frameworks (Foundation, SwiftUI, …) have
    /// no standalone on-disk binary — they live only in the dyld shared cache,
    /// so this is the only way to reach their metadata.
    public static func loadMachO(
        path: String?,
        architecture: String? = nil,
        image: String? = nil,
        imagePath: String? = nil,
        cachePath: String? = nil,
        binary: String? = nil,
        allowingWideAddresses: Bool = false
    ) throws -> MachOFile {
        if image != nil, imagePath != nil {
            throw BinaryLoadError("Pass only one of --image or --image-path.")
        }
        if image != nil || imagePath != nil {
            let selector: ImageSelector = image.map(ImageSelector.name) ?? .path(imagePath ?? "")
            let machO = try loadFromDyldCache(cachePath: cachePath, selector: selector)
            try requireArchitecture(architecture, of: machO)
            return machO
        }
        if cachePath != nil {
            throw BinaryLoadError("--cache needs --image or --image-path to choose an image from the cache.")
        }
        guard let path else {
            throw BinaryLoadError("Provide a binary path, or --image <name> to read from the dyld shared cache.")
        }
        // Accept a Mach-O, or an .app/.framework/.ipa to dig the binary out of.
        return try load(
            path: resolveBinaryInput(path, binary: binary), architecture: architecture,
            allowingWideAddresses: allowingWideAddresses)
    }

    /// Extract a single image from a dyld shared cache as a cache-aware
    /// `MachOFile` — so Swift-metadata pointers resolve through the cache and
    /// the existing dump pipeline works unchanged.
    ///
    /// - Parameters:
    ///   - cachePath: Path to a `dyld_shared_cache_*` file. `nil` uses the
    ///     running host's cache (`FullDyldCache.host`).
    ///   - selector: Which image to pull out.
    public static func loadFromDyldCache(
        cachePath: String?,
        selector: ImageSelector
    ) throws -> MachOFile {
        let cache = try openDyldCache(cachePath: cachePath)
        let matches: (MachOFile) -> Bool
        switch selector {
        case .name(let name): matches = { imageName(of: $0) == name }
        case .path(let path): matches = { $0.imagePath == path }
        }
        // A name can belong to several images: the macOS library and its Mac
        // Catalyst copy under /System/iOSSupport, or a framework and its
        // accessibility bundle. Cache order is no reason to prefer one, so an
        // ambiguous name declines and lists the install paths to choose from.
        if case .name(let name) = selector {
            let named = cache.machOFiles().filter(matches)
            if named.count > 1 {
                throw BinaryLoadError(ambiguousImageNameMessage(name, paths: named.map(\.imagePath)))
            }
        }
        guard let image = cache.machOFiles().first(where: matches) else {
            switch selector {
            case .name(let name):
                throw BinaryLoadError(
                    "Image '\(name)' not found in the dyld shared cache. "
                    + "Use --list-images to see what's available, or --image-path with a full install path."
                )
            case .path(let path):
                throw BinaryLoadError("Image path '\(path)' not found in the dyld shared cache.")
            }
        }
        return image
    }

    static func ambiguousImageNameMessage(_ name: String, paths: [String]) -> String {
        "Image '\(name)' names \(paths.count) images in the dyld shared cache; "
            + "choose one with --image-path:\n" + paths.sorted().map { "  " + $0 }.joined(separator: "\n")
    }

    /// Install paths of every image in the cache, sorted. Backs `--list-images`.
    public static func dyldCacheImagePaths(cachePath: String?) throws -> [String] {
        try openDyldCache(cachePath: cachePath).machOFiles().map(\.imagePath).sorted()
    }

    private static func openDyldCache(cachePath: String?) throws -> FullDyldCache {
        if let cachePath {
            // A cache's subcaches sit beside the file itself, not beside a link to it.
            let cachePath = try followingSymlinks(cachePath)
            let url = URL(fileURLWithPath: cachePath)
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw BinaryLoadError("Dyld shared cache not found: \(cachePath)")
            }
            // MachOKit reads a whole `dyld_cache_header` at offset 0 *before* it
            // checks the magic, via a `try!`, so a file shorter than that struct
            // trips its `precondition(data.count >= layoutSize)` and aborts the
            // process — uncatchable, empty stderr, exactly the container-trap
            // class the Mach-O preflight exists for. Probed: 5 of 7 malformed
            // caches crashed, all shorter than the header; every file at least
            // this long instead declines cleanly through MachOKit's own magic and
            // cpu-type checks. So one size guard closes the whole class.
            //
            // The threshold is read from the type rather than hardcoded, so it
            // tracks the struct if MachOKit's header grows. The host-cache branch
            // below is left unguarded: it is the running system's cache, not a
            // user-supplied path, so it cannot be short.
            let headerSize = DyldCacheHeader.layoutSize
            let fileSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? nil
            if let fileSize, fileSize < headerSize {
                throw BinaryLoadError(
                    "Not a dyld shared cache: \(cachePath) — file is \(fileSize) byte(s), "
                    + "shorter than a \(headerSize)-byte cache header"
                )
            }
            do {
                return try FullDyldCache(url: url)
            } catch {
                throw BinaryLoadError("Not a dyld shared cache: \(cachePath) (\(error))")
            }
        }
        guard let host = FullDyldCache.host else {
            throw BinaryLoadError(
                "No host dyld shared cache is available on this system. "
                + "Pass --cache with a path to a dyld_shared_cache_* file."
            )
        }
        return host
    }

    /// Binary file name without extension: `.../Foundation` → `Foundation`,
    /// `.../libswiftCore.dylib` → `libswiftCore`.
    static func imageName(of machO: MachOFile) -> String {
        let last = (machO.imagePath as NSString).lastPathComponent
        return (last as NSString).deletingPathExtension
    }
}
