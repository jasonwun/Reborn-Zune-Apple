import Foundation
import PackagePlugin

/// SwiftPM build tool plugin that compiles `.metal` source files into a
/// `default.metallib` placed in the target's resources bundle.
///
/// SwiftPM as of Swift 6.3 does not auto-compile `.metal` files (it only
/// copies them); this plugin closes that gap so
/// `ShaderLibrary.bundle(.module)` can find the precompiled library at
/// runtime. The app ships on macOS only, so the plugin always compiles
/// against the `macosx` SDK via `xcrun --sdk macosx`.
@main
struct MetalCompilerPlugin: BuildToolPlugin {
    func createBuildCommands(
        context: PluginContext,
        target: Target
    ) async throws -> [Command] {
        // We need a concrete `SwiftSourceModuleTarget` for access to
        // `directoryURL` under tools-version 6.0. The protocol-level
        // accessor was only added in tools-version 6.1.
        guard let sourceTarget = target as? SwiftSourceModuleTarget else { return [] }

        // Discover all .metal files under the target's source directory.
        // `sourceFiles` doesn't list .metal because we exclude the file
        // from sources to suppress the SwiftPM "unhandled file" warning.
        let metalFiles = Self.findMetalFiles(in: sourceTarget.directoryURL)
        guard !metalFiles.isEmpty else { return [] }

        // The plugin is invoked once at plan-generation time. Each command
        // runs a tiny shell launcher that calls `xcrun --sdk macosx metal`
        // (or `metallib`) at build time.
        let work = context.pluginWorkDirectoryURL
        let airDir = work.appending(path: "air", directoryHint: .isDirectory)
        let metallibURL = work.appending(path: "default.metallib")
        let metalScript = work.appending(path: "metal_compile.sh")
        let metallibScript = work.appending(path: "metal_link.sh")

        // Write the launcher scripts for `xcrun metal` / `xcrun metallib`.
        try? FileManager.default.createDirectory(
            at: airDir,
            withIntermediateDirectories: true
        )
        try Self.writeDispatchScript(at: metalScript, isLinker: false)
        try Self.writeDispatchScript(at: metallibScript, isLinker: true)

        var airOutputs: [URL] = []
        var commands: [Command] = []

        for metalFile in metalFiles {
            let airName = metalFile
                .deletingPathExtension()
                .lastPathComponent + ".air"
            let airOut = airDir.appending(path: airName)
            airOutputs.append(airOut)

            commands.append(
                .buildCommand(
                    displayName: "Metal compile \(metalFile.lastPathComponent)",
                    executable: URL(fileURLWithPath: "/bin/sh"),
                    arguments: [
                        metalScript.path,
                        metalFile.path,
                        airOut.path,
                    ],
                    inputFiles: [metalFile],
                    outputFiles: [airOut]
                )
            )
        }

        // Link all .air files into a single default.metallib. The plugin
        // declares this as an output file, which SwiftPM treats as a
        // resource of the target — it ends up in Bundle.module so
        // ShaderLibrary.bundle(.module) can find it.
        var linkArgs: [String] = [metallibScript.path, metallibURL.path]
        linkArgs += airOutputs.map(\.path)

        commands.append(
            .buildCommand(
                displayName: "Metal link default.metallib",
                executable: URL(fileURLWithPath: "/bin/sh"),
                arguments: linkArgs,
                inputFiles: airOutputs,
                outputFiles: [metallibURL]
            )
        )

        return commands
    }

    /// Author the helper shell script that runs `xcrun metal` (or
    /// `xcrun metallib`) against the macOS SDK.
    private static func writeDispatchScript(at url: URL, isLinker: Bool) throws {
        let contents: String
        if isLinker {
            contents = """
            #!/bin/sh
            # First arg: output metallib. Remaining args: input .air files.
            set -e
            OUT="$1"
            shift
            xcrun --sdk macosx metallib "$@" -o "$OUT"
            """
        } else {
            contents = """
            #!/bin/sh
            # Args: <input.metal> <output.air>
            set -e
            METAL_IN="$1"
            AIR_OUT="$2"
            xcrun --sdk macosx metal -c "$METAL_IN" -o "$AIR_OUT"
            """
        }
        try contents.write(to: url, atomically: true, encoding: .utf8)
        // chmod +x.
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: url.path
        )
    }

    private static func findMetalFiles(in directory: URL) -> [URL] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var results: [URL] = []
        for case let url as URL in enumerator {
            if url.pathExtension == "metal" {
                results.append(url)
            }
        }
        return results.sorted { $0.path < $1.path }
    }
}
