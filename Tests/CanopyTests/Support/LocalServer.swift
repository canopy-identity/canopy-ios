import Foundation
import Network

/// A plain HTTP server on the loopback address, answering every request with one fixed answer
/// and recording what arrived, so a test can send a real `URLSession` request and see where it
/// went.
///
/// `@unchecked Sendable` because the compiler cannot see that `NSLock` guards `received`: every
/// access goes through the lock.
final class LocalServer: @unchecked Sendable {
  private let listener: NWListener
  private let queue = DispatchQueue(label: "LocalServer")
  private let lock = NSLock()
  private var received: [String] = []
  private let answer: @Sendable (UInt16) -> String

  /// A server answering with what `answer` writes, given its own port.
  init(answer: @escaping @Sendable (UInt16) -> String) throws {
    let parameters = NWParameters.tcp

    parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: "127.0.0.1", port: .any)
    listener = try NWListener(using: parameters)
    self.answer = answer
  }

  /// The heads of the requests that arrived, each its request line and headers.
  var requests: [String] {
    lock.lock()
    defer { lock.unlock() }

    return received
  }

  /// Start listening, returning the port.
  func start() async throws -> UInt16 {
    listener.newConnectionHandler = { [weak self] connection in
      self?.serve(connection)
    }

    return try await withCheckedThrowingContinuation { continuation in
      let resumed = Locked(false)

      listener.stateUpdateHandler = { [listener] state in
        let port: Result<UInt16, any Error>?

        switch state {
        case .ready:
          port = .success(listener.port?.rawValue ?? 0)
        case .failed(let error):
          port = .failure(error)
        default:
          port = nil
        }

        guard let port else {
          return
        }

        let first = resumed.withLock { done in
          defer { done = true }

          return !done
        }

        if first {
          continuation.resume(with: port)
        }
      }
      listener.start(queue: queue)
    }
  }

  func stop() {
    listener.cancel()
  }

  private func serve(_ connection: NWConnection) {
    connection.start(queue: queue)
    read(connection, Data())
  }

  private func read(_ connection: NWConnection, _ head: Data) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) {
      [weak self] data, _, done, error in
      guard let self else {
        return
      }

      var head = head

      head.append(data ?? Data())

      if let end = head.range(of: Data("\r\n\r\n".utf8)) {
        let text = String(decoding: head[..<end.lowerBound], as: UTF8.self)

        lock.lock()
        received.append(text)
        lock.unlock()

        let port = listener.port?.rawValue ?? 0

        connection.send(
          content: Data(answer(port).utf8),
          completion: .contentProcessed { _ in connection.cancel() })

        return
      }

      if done || error != nil {
        connection.cancel()

        return
      }

      read(connection, head)
    }
  }
}
