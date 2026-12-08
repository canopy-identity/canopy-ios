// Generates the files this repository keeps in step with what Canopy
// publishes: Swift types for the OpenAPI schemas listed in Tools/sources.json
// and those they refer to, written into Sources/Canopy/Generated/, and the
// conformance cases, written into Tests/CanopyTests/Resources/.
//
// Each is read from the URL Canopy publishes it at rather than vendored,
// because this repository is separate from the API's. A copy made by hand or
// by a job is a second version of the truth that can fall behind the first;
// the URL is the one customers get.
//
// The output IS committed. The repository builds without network access, a
// reader can see the types without running anything, and a diff of these
// files is a readable record of what changed in the API. The `--check` mode
// keeps that honest: CI regenerates and fails when a committed file no longer
// matches what is published.
//
//   swift run --package-path Tools generate            write the files
//   swift run --package-path Tools generate --check    fail if a committed file is stale
//
// Each source has its own override (named in Tools/sources.json), a URL or a
// local path, which is how you develop against an unreleased API.

import Foundation

/// The checked-in list of what is generated, from where, and into which file.
struct SourceList: Decodable {
  struct OpenAPISource: Decodable {
    let url: String
    let override: String
    let output: String
    let schemas: [String]
    /// The Swift name of each schema emitted as a public type, by schema.
    /// Every schema these refer to is public too.
    let `public`: [String: String]?
  }

  struct ConformanceSource: Decodable {
    let url: String
    let override: String
    let output: String
  }

  let openapi: [OpenAPISource]
  let conformance: [ConformanceSource]
}

/// A source could not be read: no answer, a failure status, a missing file, or
/// content that is not JSON. A missing precondition, not a sign that the API
/// changed.
struct Unreachable: Error {
  let reason: String
}

/// Tools/sources.json describes something the tool cannot do.
struct ConfigurationError: Error, CustomStringConvertible {
  let description: String
}

/// One file this tool keeps in step with something Canopy publishes.
struct Artifact {
  enum Kind {
    case openapi(schemas: [String], publicNames: [String: String])
    case conformance
  }

  /// Repository-relative, for messages.
  let name: String
  let output: URL
  /// Where it is read from this run: the override when one is set.
  let source: String
  /// The canonical URL, which is what a generated header names.
  let canonicalSource: String
  let kind: Kind
  /// What to do when the file is stale, beyond regenerating.
  let staleAdvice: String
}

@main
struct Generate {
  static func main() async {
    let checkOnly = CommandLine.arguments.dropFirst().contains("--check")
    let root = repositoryRoot()
    let artifacts: [Artifact]

    do {
      artifacts = try loadArtifacts(root: root)
    } catch {
      printError("✗ generate: could not read Tools/sources.json\n  \(error)")
      exit(1)
    }

    var failed = false
    var declaredBy: [String: String] = [:]

    for artifact in artifacts {
      let generated: String

      do {
        let produced = try await produce(artifact)

        generated = produced.content

        // The generated files share one module, so a name two of them declare
        // would not compile.
        for name in produced.typeNames {
          if let other = declaredBy[name] {
            throw ConfigurationError(
              description: "\(artifact.name) and \(other) both declare \(name); give one a "
                + "name in the public map of Tools/sources.json"
            )
          }

          declaredBy[name] = artifact.name
        }
      } catch let error as Unreachable {
        if !checkOnly {
          printError("✗ generate: could not read \(artifact.source)\n  \(error.reason)")
          exit(1)
        }

        // Skipped, loudly. Silence here would read as "the file is current".
        printOutput(
          "⊘ generate --check: SKIPPED: could not reach \(artifact.source)\n"
            + "  \(error.reason)\n"
            + "  The committed \(artifact.name) was NOT verified against it."
        )
        continue
      } catch {
        // The source was read but cannot be turned into the file: a schema
        // uses a construct the generator does not handle. That is a real
        // failure in either mode, never a skip.
        printError(
          "✗ generate: could not generate \(artifact.name) from \(artifact.source)\n  \(error)")

        if !checkOnly {
          exit(1)
        }

        failed = true
        continue
      }

      if !checkOnly {
        do {
          try FileManager.default.createDirectory(
            at: artifact.output.deletingLastPathComponent(),
            withIntermediateDirectories: true
          )
          try Data(generated.utf8).write(to: artifact.output, options: .atomic)
        } catch {
          printError("✗ generate: could not write \(artifact.name)\n  \(error)")
          exit(1)
        }

        let lines = generated.split(separator: "\n", omittingEmptySubsequences: false).count - 1

        printOutput("✓ generated \(artifact.name) (\(lines) lines) from \(artifact.source)")
        continue
      }

      guard let existing = try? Data(contentsOf: artifact.output) else {
        printError(
          "✗ generate --check: \(artifact.name) is missing. Run `swift run --package-path Tools generate`."
        )
        failed = true
        continue
      }

      if existing != Data(generated.utf8) {
        printError(
          "✗ generate --check: \(artifact.name) is stale: what Canopy publishes no longer matches "
            + "the committed file.\n\n"
            + "  Run `swift run --package-path Tools generate` and commit the result. "
            + artifact.staleAdvice
        )
        failed = true
        continue
      }

      printOutput("✓ generate --check: committed \(artifact.name) matches \(artifact.source)")
    }

    exit(failed ? 1 : 0)
  }

  /// A result, on standard output. Written unbuffered, like `printError`, so
  /// the two stay in order when both go to one log.
  static func printOutput(_ message: String) {
    FileHandle.standardOutput.write(Data((message + "\n").utf8))
  }

  /// A failure, on standard error, as the JavaScript SDK's generator writes it.
  static func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
  }

  /// The repository root, found from this file's own path
  /// (`Tools/Sources/generate/Generate.swift`), so the tool writes to the same
  /// place whatever directory it is run from.
  static func repositoryRoot() -> URL {
    var url = URL(fileURLWithPath: #filePath)

    for _ in 0..<4 {
      url.deleteLastPathComponent()
    }

    return url
  }

  static func loadArtifacts(root: URL) throws -> [Artifact] {
    let data = try Data(contentsOf: root.appendingPathComponent("Tools/sources.json"))
    let list = try JSONDecoder().decode(SourceList.self, from: data)
    let environment = ProcessInfo.processInfo.environment
    var artifacts: [Artifact] = []

    for entry in list.openapi {
      artifacts.append(
        Artifact(
          name: entry.output,
          output: root.appendingPathComponent(entry.output),
          source: environment[entry.override] ?? entry.url,
          canonicalSource: entry.url,
          kind: .openapi(schemas: entry.schemas, publicNames: entry.public ?? [:]),
          staleAdvice: "If the API changed in a way that breaks callers, say so in CHANGELOG.md."
        )
      )
    }

    for entry in list.conformance {
      artifacts.append(
        Artifact(
          name: entry.output,
          output: root.appendingPathComponent(entry.output),
          source: environment[entry.override] ?? entry.url,
          canonicalSource: entry.url,
          kind: .conformance,
          staleAdvice: "Canopy changed what a session client must do: run the suite, and make the "
            + "SDK answer the new cases before releasing."
        )
      )
    }

    let names = artifacts.map(\.name)

    guard Set(names).count == names.count else {
      throw ConfigurationError(description: "two entries write the same file")
    }

    return artifacts
  }

  /// The file's content, and the Swift type names it declares.
  static func produce(_ artifact: Artifact) async throws -> (content: String, typeNames: [String]) {
    let bytes = try await read(artifact.source)
    let document: JSON

    do {
      document = try JSONParser.parse(bytes)
    } catch {
      throw Unreachable(reason: "\(error)")
    }

    switch artifact.kind {
    case .openapi(let schemas, let publicNames):
      let emitter = try SwiftEmitter(document: document, listed: schemas, publicNames: publicNames)
      let content = try emitter.emit(header: swiftHeader(source: artifact.canonicalSource))

      return (content, emitter.order.compactMap { emitter.names[$0] })
    case .conformance:
      // Re-serialized, so the committed bytes depend on the content alone and
      // not on how the source happened to be formatted.
      return (document.formatted(), [])
    }
  }

  /// The header of a generated Swift file. It names the canonical URL, never
  /// the source actually read: otherwise generating from a local file and
  /// checking against the URL would differ over the header alone.
  static func swiftHeader(source: String) -> String {
    """
    // GENERATED FILE: do not edit.
    //
    // Produced by `swift run --package-path Tools generate` from Canopy's published OpenAPI
    // document, for the schemas listed in Tools/sources.json and every schema they refer to.
    // Edit the API, not this file: `swift run --package-path Tools generate --check` fails when
    // it is stale, so a hand edit is reverted by the next run.
    //
    // Source: \(source)


    """
  }

  /// The bytes of a source: fetched when it is an `http` or `https` URL, read
  /// from disk otherwise.
  static func read(_ source: String) async throws -> [UInt8] {
    guard source.hasPrefix("https://") || source.hasPrefix("http://") else {
      guard let data = FileManager.default.contents(atPath: source) else {
        throw Unreachable(reason: "no such file: \(source)")
      }

      return Array(data)
    }

    guard let url = URL(string: source) else {
      throw Unreachable(reason: "not a valid URL: \(source)")
    }

    // An ephemeral session keeps no cache, so a check always compares with
    // what is published now.
    let session = URLSession(configuration: .ephemeral)
    let data: Data
    let response: URLResponse

    do {
      (data, response) = try await session.data(for: URLRequest(url: url, timeoutInterval: 60))
    } catch {
      throw Unreachable(reason: error.localizedDescription)
    }

    guard let status = (response as? HTTPURLResponse)?.statusCode else {
      throw Unreachable(reason: "not an HTTP response")
    }

    // Any status outside 2xx, a 404 included, means the source could not be
    // read: the same rule as `response.ok` in the JavaScript SDK's generator.
    guard (200..<300).contains(status) else {
      throw Unreachable(
        reason: "\(status) \(HTTPURLResponse.localizedString(forStatusCode: status))")
    }

    return Array(data)
  }
}
