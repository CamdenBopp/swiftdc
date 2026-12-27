import Foundation
import PackagePlugin

/// Writes the checkout's git revision into a source file of the target, so
/// `swiftdc --version` can say which source built it (F7 of
/// docs/STABLE-1.0.md).
///
/// The revision is the 12-digit commit, with `+modified` when a tracked file
/// differs from it, or `unknown` where there is no git checkout (a source
/// archive). It runs before every build and rewrites the file only when the
/// text changes, so an unchanged revision recompiles nothing.
@main
struct SourceRevision: BuildToolPlugin {
    static let script = """
        set -e
        mkdir -p "$1"
        revision=$(GIT_OPTIONAL_LOCKS=0 git -C "$2" rev-parse --short=12 HEAD 2>/dev/null || echo unknown)
        if [ "$revision" != unknown ] && ! GIT_OPTIONAL_LOCKS=0 git -C "$2" diff --quiet HEAD -- 2>/dev/null; then
          revision="$revision+modified"
        fi
        text="enum SourceRevision { static let value = \\"$revision\\" }"
        [ -f "$1/SourceRevision.swift" ] && [ "$(cat "$1/SourceRevision.swift")" = "$text" ] || echo "$text" > "$1/SourceRevision.swift"
        """

    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let output = context.pluginWorkDirectoryURL.appending(path: "Generated")
        return [.prebuildCommand(
            displayName: "Record the source revision",
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", Self.script, "sh", output.path, context.package.directoryURL.path],
            outputFilesDirectory: output)]
    }
}
