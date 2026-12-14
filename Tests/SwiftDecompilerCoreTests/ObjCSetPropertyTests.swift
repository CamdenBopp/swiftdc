import Foundation
import Testing
@testable import SwiftDecompilerCore

/// objcsetproperty.m: a tail call to `objc_setProperty…` is an ivar
/// assignment only on the object it is given, and only self's ivars
/// have names here.
@Test func thePropertySetterHelperAssignsOnlySelfsIvarIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCSetProperty.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let expected = [
        "setAname:": "self->_aname = arg0",
        "setCname:": "self->_cname = [arg0 copy]",
        "setMine:": "self->_aname = arg0",
        // x0 is the first argument, not self.
        "setOn:name:": "objc_setProperty_atomic(arg0, ?, arg1, 8)",
    ]
    for (symbol, statement) in expected.sorted(by: { $0.key < $1.key }) {
        let function = try #require(functions.first { $0.objcMethod?.selector == symbol }, "\(symbol)")
        for text in [function.renderPseudo(), function.renderStructured()] {
            let body = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.hasPrefix("//") && !$0.hasSuffix("{") && !$0.hasSuffix(":") && $0 != "}" }
            #expect(body == [statement], "\(symbol): \(text)")
        }
    }
}
