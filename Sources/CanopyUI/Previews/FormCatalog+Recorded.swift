#if DEBUG
  import Foundation

  extension FormCatalog {
    /// The configuration, wording and look the conformance bundle in this repository recorded,
    /// read from the checkout the package was built from: what the previews draw on.
    struct Recorded {
      let config: Data
      let text: Data
      let theme: Data
      /// The account form's words.
      let accountText: Data
    }

    /// The recorded reads, from the conformance bundle beside the tests.
    static func recorded(filePath: String = #filePath) throws -> Recorded {
      let root = URL(fileURLWithPath: filePath)
        .deletingLastPathComponent()  // Previews
        .deletingLastPathComponent()  // CanopyUI
        .deletingLastPathComponent()  // Sources
        .deletingLastPathComponent()
      let bundle = root.appendingPathComponent(
        "Tests/CanopyTests/Resources/direct-conformance.json")
      let json = try JSONSerialization.jsonObject(with: Data(contentsOf: bundle))

      func answer(_ call: String, _ caseName: String) throws -> Data {
        guard let cases = (json as? [String: Any])?["cases"] as? [[String: Any]],
          let found = cases.first(where: { $0["name"] as? String == caseName }),
          let steps = found["steps"] as? [[String: Any]]
        else {
          throw Failure.unreadable(caseName)
        }

        for step in steps where (step["call"] as? [String: Any])?["name"] as? String == call {
          for exchange in step["exchanges"] as? [[String: Any]] ?? [] {
            if let response = exchange["response"] as? [String: Any],
              response["status"] as? Int == 200,
              let data = (response["body"] as? [String: Any])?["data"]
            {
              return try JSONSerialization.data(withJSONObject: data)
            }
          }
        }

        throw Failure.unreadable(call)
      }

      return Recorded(
        config: try answer("get_config", "config-reads"),
        text: try answer("get_text", "config-reads"),
        theme: try answer("get_theme", "config-theme-reads"),
        accountText: try answer("get_text", "config-reads-account"))
    }
  }
#endif
