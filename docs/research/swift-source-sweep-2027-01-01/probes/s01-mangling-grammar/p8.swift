// Probe 8: declarations named by a macro expansion (`#Preview` makes a type with a unique name, fMf_/fMu_).
import SwiftUI

public struct Badge: View {
  public var count: Int
  public init(count: Int) { self.count = count }
  public var body: some View { Text("n \(count)") }
}

#Preview("badge") { Badge(count: 3) }
