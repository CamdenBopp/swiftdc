// Each await's completion handler is a block the compiler implements
// (`@objc completion handler block implementation …`), entered by the C
// block convention: the block in x0, then the block's formals.
//
// awaitChecked: throws the error where `ok` (x1) is zero, else resumes
// with `value` (x2): 37 here. awaitFlagged: throws where `failed` (x1) is
// nonzero, else resumes with `value`: 41 here. awaitRatio and awaitSpan
// have a formal that is not one general register.
import Foundation

@inline(never) public func awaitChecked(_ l: CFLoader) async throws -> Int { try await l.checked() }
@inline(never) public func awaitFlagged(_ l: CFLoader) async throws -> Int { try await l.flagged() }
@inline(never) public func awaitRatio(_ l: CFLoader) async throws -> Double { try await l.ratio() }
@inline(never) public func awaitSpan(_ l: CFLoader) async throws -> Int { try await l.span().length }
