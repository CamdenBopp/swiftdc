import Foundation
import Testing
@testable import SwiftDecompilerCore

/// How an imported struct is passed is not in the caller's image. The
/// library that defines it shows a layout too large for registers, or an
/// address-only field, and only then is the type taken as passed by
/// address. receiverkit.swift is built plain and with library evolution.
@Test(arguments: [("libReceiverUse.opt.dylib", "ReceiverKit"), ("libReceiverUseResilient.opt.dylib", "ReceiverKitResilient"),
                  ("libReceiverUse.dylib", "ReceiverKit"), ("libReceiverUseResilient.size.dylib", "ReceiverKitResilient")])
func onlyATypeItsLibraryShowsByAddressIsTakenSoIfPresent(image: String, module: String) throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    // Found through the image's run path, `@loader_path`.
    let providers = ProviderEvidence.providerPaths(of: machO).map { URL(fileURLWithPath: $0).lastPathComponent }
    #expect(providers == ["lib\(module).dylib"])
    // Five is five words. Opaque stores an `Any`. One, Two, Four, Holder,
    // FrozenOne and Empty fit in registers: under library evolution they
    // may still go by address, and that is not concluded here.
    #expect(ProviderEvidence.byAddressTypes(for: machO) == ["\(module).Five", "\(module).Opaque"])
}

/// An image with no library of its own to read has no such evidence.
@Test func anImageWithoutAProviderOnDiskHasNoEvidenceIfPresent() throws {
    let path = "Fixtures/Sample/libReceiverKit.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    #expect(ProviderEvidence.providerPaths(of: machO).isEmpty)
    #expect(ProviderEvidence.byAddressTypes(for: machO).isEmpty)
}
