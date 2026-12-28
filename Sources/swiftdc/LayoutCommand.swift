import ArgumentParser
import Foundation
import SwiftDecompilerCore

struct LayoutCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "layout",
        abstract: "Show each Swift type's stored-property layout: byte offset → field.",
        discussion: """
        Offsets come from __swift5_fieldmd metadata and are computed offline, so \
        they are runtime-exact and — unlike method signatures — survive stripping \
        completely. This is the reverse index that turns `ldr x8, [x0, #0x10]` \
        into `self.name`.

        Offsets are trustworthy only as a PREFIX. Swift lays out fields in \
        declaration order, and the first field that cannot be resolved (a \
        resilient cross-module type, an existential, an unsubstituted generic) \
        makes every offset after it unknown rather than merely unnamed. Where \
        that happens the type is reported with its trusted limit and the reason, \
        and nothing past it is named.
        """
    )

    @Argument(help: "Path to the Mach-O (or fat) binary, .app, .framework, or .ipa.")
    var path: String?

    @Option(name: [.short, .customLong("arch")], help: "Architecture slice for fat binaries.")
    var architecture: String?

    @Option(name: .customLong("image"), help: "Read this image from the dyld shared cache by name.")
    var image: String?

    @Option(name: .customLong("image-path"), help: "Read this image from the dyld shared cache by full install path.")
    var imagePath: String?

    @Option(name: .customLong("cache"), help: "Path to a dyld_shared_cache_* file.")
    var cache: String?

    @Flag(name: .customLong("list-images"), help: "List every image install path in the dyld shared cache and exit.")
    var listImages = false

    @Option(name: .customLong("binary"), help: "For an .app/.framework/.ipa: analyze this embedded binary by name.")
    var binary: String?

    @Option(name: [.short, .long], help: "Only show types whose name contains this string.")
    var type: String?

    @Flag(name: .customLong("self-index"), help: "Instead of layouts, list each function address whose `self` type is known from a class vtable slot. This is what makes field naming work on a stripped binary — run it before and after `strip -x -S` to see it survive.")
    var selfIndex = false

    @Option(name: .long, help: "Resolve one offset into this type, as `swiftdc layout Bin --type Dog --at 0x10`.")
    var at: String?

    @Option(name: .long, help: "Access width in bytes for --at. Default 8.")
    var bytes: Int = 8

    @Option(name: [.short, .long], help: "Write output to a file instead of stdout.")
    var output: String?

    @Flag(name: .long, help: "Emit structured JSON.")
    var json = false

    /// `--at` answers in text only. `--json` with it was accepted and
    /// ignored, so a caller parsing the output got text with exit 0.
    func validate() throws {
        if at != nil, json { throw ValidationError("--at prints text: --json is not supported with it") }
    }

    func run() throws {
        if listImages {
            try emit(BinaryLoader.dyldCacheImagePaths(cachePath: cache).joined(separator: "\n"), to: output)
            return
        }
        let machO = try BinaryLoader.loadMachO(
            path: path, architecture: architecture, image: image, imagePath: imagePath, cachePath: cache, binary: binary
        )
        if selfIndex {
            try emit(renderSelfIndex(SelfTypeIndex.build(in: machO)), to: output)
            return
        }
        var maps = try FieldMapBuilder.build(in: machO)
        if let needle = type?.lowercased() {
            maps = maps.filter { $0.key.lowercased().contains(needle) }
        }
        var unnamed = UnnamedStorage.comments(in: machO)
        if let needle = type?.lowercased() {
            unnamed = unnamed.filter { $0.type.lowercased().contains(needle) }
        }
        guard !maps.isEmpty || !unnamed.isEmpty else {
            try emit(json ? JSONSchema.layout.document(["types": [Any]()]) : "// No Swift types with a resolvable field layout.", to: output)
            return
        }

        if let at {
            try emit(renderLookup(maps, at: at), to: output)
            return
        }
        try emit(json ? renderJSON(maps, unnamed: unnamed) : renderText(maps, unnamed: unnamed), to: output)
    }

    private func renderSelfIndex(_ index: SelfTypeIndex) -> String {
        guard index.count > 0 else {
            return json ? JSONSchema.layoutSelfIndex.document(["bindings": [Any]()]) : "// No class vtable slots — no `self` bindings."
        }
        if json {
            let payload = index.all.map { entry -> [String: Any] in
                guard case .vtableSlot(let type, let slot) = entry.binding.source else { return [:] }
                return [
                    "address": "0x" + String(entry.address, radix: 16),
                    "selfType": entry.binding.selfTypeName,
                    "kind": entry.binding.kind,
                    "isInstance": entry.binding.isInstance,
                    "source": ["vtableSlot": ["type": type, "slot": slot]],
                ]
            }
            return JSONSchema.layoutSelfIndex.document(["bindings": payload])
        }
        var lines = index.all.map { entry -> String in
            guard case .vtableSlot(_, let slot) = entry.binding.source else { return "" }
            let receiver = entry.binding.isInstance ? "self" : "Self (metatype)"
            return "0x\(String(entry.address, radix: 16))  \(entry.binding.selfTypeName).\(entry.binding.kind)  slot \(slot)  \(receiver)"
        }
        lines.append("")
        lines.append("\(index.count) functions have a known `self` type, from class vtable slots — no symbols required.")
        return lines.joined(separator: "\n")
    }

    /// `--at`: the exact query the disassembler will make.
    private func renderLookup(_ maps: [String: FieldMap], at: String) throws -> String {
        let trimmed = at.hasPrefix("0x") ? String(at.dropFirst(2)) : at
        guard let offset = Int(trimmed, radix: at.hasPrefix("0x") ? 16 : 10) else {
            throw ValidationError("--at must be a decimal or 0x-prefixed offset")
        }
        var lines: [String] = []
        for (name, map) in maps.sorted(by: { $0.key < $1.key }) {
            switch map.lookup(offset: offset, bytes: bytes) {
            case .success(let hit):
                lines.append("\(name)  +0x\(String(offset, radix: 16)) [\(bytes)] -> self.\(hit.rendered)")
            case .failure(let reason):
                lines.append("\(name)  +0x\(String(offset, radix: 16)) [\(bytes)] -> <unnamed: \(describe(reason))>")
            }
        }
        return lines.joined(separator: "\n")
    }

    private func renderText(_ maps: [String: FieldMap], unnamed: [(type: String, comment: String)]) -> String {
        var blocks: [String] = []
        for (name, map) in maps.sorted(by: { $0.key < $1.key }) {
            // A layout that stopped at a field it could not resolve has an
            // understated size: `Widget // instance size 0 bytes` for a class
            // whose ObjC ancestor is unresolved, 97 for a 152-byte struct.
            let size = map.trustLimitReason == nil
                ? "instance size \(map.instanceSize) bytes"
                : map.trustedOffsetLimit > 0
                    ? "instance size unknown (at least \(map.trustedOffsetLimit) bytes)"
                    : "instance size unknown"
            var lines = ["\(name)  // \(size)"]
            for field in map.fields {
                let offset = "0x" + String(field.offset, radix: 16)
                lines.append("  +\(offset.padding(toLength: max(6, offset.count), withPad: " ", startingAt: 0)) \(field.bytes)B  \(field.name): \(Self.typeText(of: field, in: map))")
            }
            if let reason = map.trustLimitReason {
                lines.append("  // offsets past 0x\(String(map.trustedOffsetLimit, radix: 16)) are NOT trusted: \(reason)")
            }
            blocks.append(lines.joined(separator: "\n"))
        }
        // A layout of nothing is no layout: these types have storage the
        // binary does not describe.
        blocks += unnamed.map { "\($0.type)  // \($0.comment)" }
        return blocks.joined(separator: "\n\n")
    }

    static func typeText(of field: (offset: Int, bytes: Int, name: String, typeMangledName: String), in map: FieldMap) -> String {
        FieldMap.printableTypeName(mangled: field.typeMangledName, resolved: map.fieldTypeNames[field.name])
    }

    private func renderJSON(_ maps: [String: FieldMap], unnamed: [(type: String, comment: String)]) -> String {
        var payload: [[String: Any]] = maps.sorted { $0.key < $1.key }.map { name, map in
            [
                "type": name,
                "instanceSize": map.trustLimitReason == nil ? map.instanceSize as Any : NSNull(),
                "trustedOffsetLimit": map.trustedOffsetLimit,
                "trustLimitReason": map.trustLimitReason as Any,
                "fields": map.fields.map {
                    ["offset": $0.offset, "bytes": $0.bytes, "name": $0.name, "type": Self.typeText(of: $0, in: map)] as [String: Any]
                },
            ] as [String: Any]
        }
        payload += unnamed.map { ["type": $0.type, "unnamedStorage": $0.comment] as [String: Any] }
        return JSONSchema.layout.document(["types": payload])
    }

    private func describe(_ failure: FieldLookupFailure) -> String {
        switch failure {
        case .pastInstanceSize(let size): return "past instance size \(size)"
        case .pastTrustedPrefix(let limit, let reason): return "past trusted prefix 0x\(String(limit, radix: 16)) — \(reason)"
        case .padding: return "padding"
        case .noLayout(let reason): return "no layout — \(reason)"
        }
    }
}
