import Foundation

struct APIError: Error, Equatable {
    let code: String
    let message: String
}

struct Ack: Decodable {}

private struct ProcedureSuccess<Output: Decodable>: Decodable {
    struct Result: Decodable { let data: Output }
    let result: Result
}

private struct ProcedureFailure: Decodable {
    struct Body: Decodable {
        struct Details: Decodable { let code: String }
        let message: String
        let data: Details
    }
    let error: Body
}

private struct AuthFailure: Decodable {
    let error: String
    let message: String?
}

final class APIClient {
    static let defaultBaseURL: URL = {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["TACK_API_URL"].flatMap(URL.init(string:)) {
            return override
        }
        return URL(string: "http://localhost:8787")!
        #else
        return URL(string: "https://tack-cxk.pages.dev")!
        #endif
    }()

    let baseURL: URL
    var onUnauthorized: () -> Void = {}
    private let session: URLSession

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()

    init(baseURL: URL = defaultBaseURL, configuration: URLSessionConfiguration = .default) {
        self.baseURL = baseURL
        configuration.timeoutIntervalForRequest = 120
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
    }

    func imageURL(_ path: String) -> URL? {
        URL(string: path, relativeTo: baseURL)?.absoluteURL
    }

    func clearCookies() {
        let storage = session.configuration.httpCookieStorage
        storage?.cookies(for: baseURL)?.forEach { storage?.deleteCookie($0) }
    }

    // MARK: tRPC

    func query<Output: Decodable>(_ procedure: String) async throws -> Output {
        try await callProcedure(URLRequest(url: procedureURL(procedure)))
    }

    func query<Output: Decodable>(_ procedure: String, _ input: some Encodable) async throws -> Output {
        try await callProcedure(Self.queryRequest(procedureURL(procedure), input))
    }

    func mutate<Output: Decodable>(_ procedure: String, _ input: some Encodable) async throws -> Output {
        try await callProcedure(Self.jsonRequest(procedureURL(procedure), input))
    }

    func mutateVoid(_ procedure: String, _ input: some Encodable) async throws {
        let (data, status) = try await send(Self.jsonRequest(procedureURL(procedure), input))
        guard (200..<300).contains(status) else {
            let _: Ack = try reportingUnauthorized { try Self.decodeProcedure(data, status: status) }
            return
        }
    }

    static func queryRequest(_ url: URL, _ input: some Encodable) throws -> URLRequest {
        let json = String(decoding: try JSONEncoder().encode(input), as: UTF8.self)
        var components = URLComponents(url: url, resolvingAgainstBaseURL: true)!
        components.percentEncodedQuery = "input=" + json.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
        return URLRequest(url: components.url!)
    }

    static func decodeProcedure<Output: Decodable>(_ data: Data, status: Int) throws -> Output {
        if (200..<300).contains(status) {
            return try decoder.decode(ProcedureSuccess<Output>.self, from: data).result.data
        }
        guard let failure = try? decoder.decode(ProcedureFailure.self, from: data) else {
            throw APIError(code: "HTTP_\(status)", message: "Something went wrong.")
        }
        throw APIError(code: failure.error.data.code, message: failure.error.message)
    }

    private func procedureURL(_ procedure: String) -> URL {
        baseURL.appending(path: "trpc/\(procedure)")
    }

    private func callProcedure<Output: Decodable>(_ request: URLRequest) async throws -> Output {
        let (data, status) = try await send(request)
        return try reportingUnauthorized { try Self.decodeProcedure(data, status: status) }
    }

    private func reportingUnauthorized<Output>(_ decode: () throws -> Output) throws -> Output {
        do {
            return try decode()
        } catch let error as APIError where error.code == "UNAUTHORIZED" {
            onUnauthorized()
            throw error
        }
    }

    // MARK: Auth

    func currentUser() async throws -> User {
        try await callAuth(URLRequest(url: authURL("me")))
    }

    func authenticate(_ mode: AuthMode, email: String, password: String) async throws -> User {
        try await callAuth(Self.jsonRequest(authURL(mode.rawValue), ["email": email, "password": password]))
    }

    func logout() async throws {
        let _: Ack = try await callAuth(Self.jsonRequest(authURL("logout"), [String: String]()))
    }

    private func authURL(_ path: String) -> URL {
        baseURL.appending(path: "api/auth/\(path)")
    }

    private func callAuth<Output: Decodable>(_ request: URLRequest) async throws -> Output {
        let (data, status) = try await send(request)
        if (200..<300).contains(status) {
            return try Self.decoder.decode(Output.self, from: data)
        }
        let failure = try? Self.decoder.decode(AuthFailure.self, from: data)
        throw APIError(
            code: failure?.error ?? "HTTP_\(status)",
            message: failure?.message ?? "Something went wrong. Try again."
        )
    }

    // MARK: Transport

    private static func jsonRequest(_ url: URL, _ body: some Encodable) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    private func send(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

enum AuthMode: String, CaseIterable {
    case login, signup
}
