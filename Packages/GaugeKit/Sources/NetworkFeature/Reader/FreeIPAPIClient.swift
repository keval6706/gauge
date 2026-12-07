import Foundation
import Network
import os

/// Looks up the public address with one HTTPS request to freeipapi.com per family.
///
/// URLSession can't choose the address family, so this opens an `NWConnection` with TLS
/// and the IP version forced to IPv4 or IPv6, sends a minimal GET and reads the answer
/// until the server closes the connection. Each lookup gives up after ``timeout``; a
/// family with no route fails at once.
///
/// The free tier needs no key and allows 60 requests a minute; Gauge sends at most two
/// per dropdown open, and only after a network change.
public struct FreeIPAPIClient: PublicAddressProviding {
    /// The service's host.
    static let host = "free.freeipapi.com"
    /// The JSON endpoint, which describes the caller when given no address.
    static let path = "/api/v1/json"
    /// How long one lookup may take.
    static let timeout: Duration = .seconds(5)
    /// The largest response read before giving up.
    static let maxResponseBytes = 32_768
    /// A generic agent naming only the app and its version.
    static let userAgent: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return "Gauge/\(version ?? "1.0")"
    }()

    /// Creates the client.
    public init() {}

    /// The public address seen over `family`.
    public func lookUp(_ family: IPFamily) async throws -> PublicAddressInfo {
        let response = try HTTPResponse.parse(try await Self.fetch(over: family))
        try response.requireOK()
        return try PublicAddressResponse.decode(response.body, family: family)
    }

    /// The raw response to one GET over `family`.
    private static func fetch(over family: IPFamily) async throws(PublicAddressError) -> Data {
        let parameters = NWParameters.tls
        if let options = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            options.version = family == .ipv4 ? .v4 : .v6
        }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: .https, using: parameters)
        let exchange = PublicAddressExchange(connection: connection)
        let request = HTTPResponse.request(host: host, path: path, userAgent: userAgent)
        do {
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    exchange.start(request: request, continuation: continuation)
                }
            } onCancel: {
                exchange.finish(.failure(.cancelled))
            }
        } catch let error as PublicAddressError {
            throw error
        } catch {
            throw .connectionFailed
        }
    }
}

/// One request and response on a connection; finishes exactly once.
private final class PublicAddressExchange: Sendable {
    private struct State {
        var continuation: CheckedContinuation<Data, any Error>?
        var received = Data()
        var finished = false
    }

    private let connection: NWConnection
    private let queue = DispatchQueue(label: "com.gauge.network.public-address")
    private let state = OSAllocatedUnfairLock(initialState: State())

    init(connection: NWConnection) {
        self.connection = connection
    }

    func start(request: Data, continuation: CheckedContinuation<Data, any Error>) {
        let alreadyFinished = state.withLock { state in
            state.continuation = continuation
            return state.finished
        }
        guard !alreadyFinished else {
            continuation.resume(throwing: PublicAddressError.cancelled)
            return
        }
        connection.stateUpdateHandler = { [self] newState in
            switch newState {
            case .ready: send(request)
            case .waiting, .failed: finish(.failure(.connectionFailed))
            case .cancelled: finish(.failure(.cancelled))
            default: break
            }
        }
        connection.start(queue: queue)
        let seconds = Double(FreeIPAPIClient.timeout.components.seconds)
        queue.asyncAfter(deadline: .now() + seconds) { [self] in finish(.failure(.timedOut)) }
    }

    private func send(_ request: Data) {
        connection.send(
            content: request,
            completion: .contentProcessed { [self] error in
                if error != nil {
                    finish(.failure(.connectionFailed))
                } else {
                    receive()
                }
            })
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8_192) { [self] data, _, isComplete, error in
            let total = state.withLock { state in
                if let data { state.received.append(data) }
                return state.received.count
            }
            if total > FreeIPAPIClient.maxResponseBytes {
                finish(.failure(.malformedResponse))
            } else if isComplete {
                finish(.success(state.withLock { $0.received }))
            } else if error != nil {
                finish(.failure(.connectionFailed))
            } else {
                receive()
            }
        }
    }

    /// Resumes the caller once and closes the connection.
    func finish(_ result: Result<Data, PublicAddressError>) {
        let continuation = state.withLock { state -> CheckedContinuation<Data, any Error>? in
            guard !state.finished else { return nil }
            state.finished = true
            defer { state.continuation = nil }
            return state.continuation
        }
        connection.cancel()
        continuation?.resume(with: result.mapError { $0 as any Error })
    }
}
