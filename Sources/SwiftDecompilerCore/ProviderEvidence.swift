import Foundation
import MachOKit
import Synchronization

/// What the libraries an image links against say about the types it
/// imports.
///
/// A caller's listing does not say how an imported struct is passed. The
/// library that defines the type does: its field metadata gives the
/// type's layout, and a struct whose stored fields lower to more than
/// four registers is passed and received by address, whether or not the
/// library was built with library evolution (swift/lib/IRGen/GenCall.cpp,
/// the direct-register limit; a resilient type is by address at any
/// size). `useFiveSum(_:_:_ o: Five)` in a client of ReceiverKit takes
/// `o`'s address in x2 because `Five` is five words, and nothing in the
/// client says so.
///
/// Only that one conclusion is drawn. A type that fits in registers in
/// the library on disk may be resilient and still go by address, so
/// "by value" is never concluded here.
///
/// The library is found the way the loader finds it: an `@rpath/` name
/// under each of the image's run paths, with `@loader_path` standing for
/// the image's own directory. A library that is not on disk, is a system
/// library, or is larger than `largestProvider` contributes nothing.
enum ProviderEvidence {
    /// A provider past this size is not opened: this is evidence for the
    /// program's own libraries, not a second whole-image analysis.
    static let largestProvider = 64 << 20

    private static let cache = Mutex<[String: Set<String>]>([:])

    /// The imported struct types that are passed by address, by qualified
    /// name, for the image at `machO.url`.
    static func byAddressTypes(for machO: MachOFile) -> Set<String> {
        guard !machO.isLoadedFromDyldCache, let key = machO.url?.path else { return [] }
        if let known = cache.withLock({ $0[key] }) { return known }
        var types: Set<String> = []
        for path in providerPaths(of: machO).sorted() {
            types.formUnion(byAddressTypes(inProviderAt: path))
        }
        cache.withLock { $0[key] = types }
        return types
    }

    /// The files of the non-system libraries `machO` links against.
    static func providerPaths(of machO: MachOFile) -> Set<String> {
        guard let directory = machO.url?.deletingLastPathComponent().path else { return [] }
        func expanded(_ path: String) -> String {
            for prefix in ["@loader_path", "@executable_path"] where path.hasPrefix(prefix) {
                return directory + path.dropFirst(prefix.count)
            }
            return path
        }
        var paths: Set<String> = []
        for dependency in machO.dependencies {
            let name = dependency.dylib.name
            var candidates: [String] = []
            if name.hasPrefix("@rpath/") {
                let leaf = String(name.dropFirst("@rpath".count))
                candidates = machO.rpaths.map { expanded($0) + leaf }
            } else if name.hasPrefix("@") {
                candidates = [expanded(name)]
            } else if !name.hasPrefix("/usr/lib/"), !name.hasPrefix("/System/") {
                candidates = [name]
            }
            // The loader takes the first run path that has the file.
            if let found = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
                paths.insert(URL(fileURLWithPath: found).standardizedFileURL.path)
            }
        }
        return paths
    }

    private static func byAddressTypes(inProviderAt path: String) -> Set<String> {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? Int,
              size <= largestProvider,
              let provider = try? BinaryLoader.load(path: path),
              let fieldMaps = try? FieldMapBuilder.build(in: provider)
        else { return [] }
        let enumCaseIndex = EnumCaseIndex.build(in: provider)
        let classTypeIndex = ClassTypeIndex.build(in: provider)
        // A struct of a library built with library evolution is by address
        // when it is resilient, and by its layout when it is `@frozen`,
        // which nothing records. A layout too large for registers is by
        // address either way, so the layout is read as if frozen.
        let layouts = fieldMaps.mapValues { map -> FieldMap in
            var frozen = map
            frozen.mayBeResilient = false
            return frozen
        }
        var types: Set<String> = []
        // Qualified names only: a bare `Five` could be the client's own.
        for (name, map) in layouts where name.contains(".") && map.isStruct == true && map.isGeneric != true {
            guard map.trustLimitReason == nil else { continue }
            // An `Any` is an opaque existential, which is address-only, and
            // so is a struct that stores one (swift/lib/SIL/IR/
            // TypeLowering.cpp, `ExistentialRepresentation::Opaque`).
            if map.fieldTypeNames.values.contains(where: { $0 == "Any" || $0 == "Swift.Any" }) {
                types.insert(name)
                continue
            }
            // A complete layout that needs more registers than a direct
            // value may take.
            guard let registers = SwiftLowering.aggregateRegisters(
                      of: name, fieldMaps: layouts, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex),
                  registers == (1, 0),
                  SwiftLowering.directAggregateRegisters(
                      of: name, fieldMaps: layouts, enumCaseIndex: enumCaseIndex, classTypeIndex: classTypeIndex) == nil
            else { continue }
            types.insert(name)
        }
        return types
    }
}
