import Foundation
import Observation

/// Sends a request. The app uses URLSession; tests answer without a network.
protocol HTTPClient: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

extension URLSession: HTTPClient {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

enum GoogleFailure: LocalizedError, Equatable {
    case notConfigured
    case signedOut
    case answered(status: Int, message: String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: "This build has no Google client ID. It goes in Local.xcconfig."
        case .signedOut: "Sign in to Google to see your calendar."
        case let .answered(status, message): "Google answered \(status): \(message)"
        }
    }
}

/// The signed-in Google account: signs in and out, and adds a fresh access token to each request.
/// The refresh token and the email stay in the Keychain; the access token, which lasts an hour,
/// only in memory.
@MainActor
@Observable
final class GoogleAccount {
    /// Opens Google's sign-in page in a sheet and returns the address it ends on.
    typealias Authenticate = (_ url: URL, _ callbackScheme: String) async throws -> URL

    private(set) var email: String?
    private(set) var isSignedIn: Bool

    let client: GoogleOAuth.Client?
    private let http: HTTPClient
    private let keychain: Keychain
    private let now: () -> Date
    private var accessToken: String?
    private var accessTokenExpiry = Date.distantPast

    private static let refreshTokenKey = "refreshToken"
    private static let emailKey = "email"
    /// Refreshed this long before Google's hour is up, so a request never carries a stale token.
    private static let expiryMargin: TimeInterval = 60

    init(
        client: GoogleOAuth.Client?,
        http: HTTPClient = URLSession.shared,
        keychain: Keychain = Keychain(service: "com.baqsylabs.aksa.google"),
        now: @escaping () -> Date = { .now }
    ) {
        self.client = client
        self.http = http
        self.keychain = keychain
        self.now = now
        isSignedIn = keychain.read(Self.refreshTokenKey) != nil
        email = keychain.read(Self.emailKey)
    }

    /// The account of this build, from the client ID in its Info.plist.
    static func fromBundle() -> GoogleAccount {
        let id = Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String ?? ""
        return GoogleAccount(client: GoogleOAuth.Client(id: id))
    }

    func signIn(authenticate: Authenticate) async throws {
        guard let client else { throw GoogleFailure.notConfigured }
        let pkce = GoogleOAuth.PKCE.random()
        let state = GoogleOAuth.randomText()
        let url = GoogleOAuth.authorizationURL(client: client, pkce: pkce, state: state)
        let callback = try await authenticate(url, client.redirectScheme)
        let code = try GoogleOAuth.code(from: callback, expectedState: state)
        let tokens = try await requestTokens(GoogleOAuth.exchangeRequest(client: client, code: code, pkce: pkce))
        guard let refreshToken = tokens.refreshToken else { throw GoogleOAuth.Failure.noCode }

        try keychain.save(refreshToken, for: Self.refreshTokenKey)
        let signedInEmail = tokens.idToken.flatMap(GoogleOAuth.email(fromIDToken:))
        if let signedInEmail { try keychain.save(signedInEmail, for: Self.emailKey) }
        keep(tokens)
        email = signedInEmail
        isSignedIn = true
    }

    /// Forgets the login on the phone and asks Google to take it back. The phone forgets it even
    /// when Google cannot be reached.
    func signOut() async {
        let refreshToken = keychain.read(Self.refreshTokenKey)
        forget()
        if let refreshToken {
            _ = try? await http.send(GoogleOAuth.revokeRequest(token: refreshToken))
        }
    }

    /// Sends a request to a Google API as the signed-in user. A token Google no longer takes is
    /// refreshed once and the request sent again.
    func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await http.send(authorized(request, token: try await validAccessToken()))
        if response.statusCode == 401 {
            accessToken = nil
            let (retried, retriedResponse) = try await http.send(authorized(request, token: try await validAccessToken()))
            return try checked(retried, retriedResponse)
        }
        return try checked(data, response)
    }

    // MARK: Tokens

    private func validAccessToken() async throws -> String {
        if let accessToken, now() < accessTokenExpiry { return accessToken }
        guard let client else { throw GoogleFailure.notConfigured }
        guard let refreshToken = keychain.read(Self.refreshTokenKey) else {
            forget()
            throw GoogleFailure.signedOut
        }
        let tokens = try await requestTokens(GoogleOAuth.refreshRequest(client: client, refreshToken: refreshToken))
        if let newRefreshToken = tokens.refreshToken {
            try keychain.save(newRefreshToken, for: Self.refreshTokenKey)
        }
        keep(tokens)
        return tokens.accessToken
    }

    private func requestTokens(_ request: URLRequest) async throws -> GoogleOAuth.Tokens {
        let (data, response) = try await http.send(request)
        guard response.statusCode == 200 else {
            let answer = try? JSONDecoder().decode(GoogleOAuth.ErrorAnswer.self, from: data)
            if answer?.needsSignIn == true {
                forget()
                throw GoogleFailure.signedOut
            }
            throw GoogleFailure.answered(
                status: response.statusCode,
                message: answer?.errorDescription ?? answer?.error ?? "no reason given"
            )
        }
        return try JSONDecoder().decode(GoogleOAuth.Tokens.self, from: data)
    }

    private func keep(_ tokens: GoogleOAuth.Tokens) {
        accessToken = tokens.accessToken
        accessTokenExpiry = now().addingTimeInterval(TimeInterval(tokens.expiresIn) - Self.expiryMargin)
    }

    private func forget() {
        keychain.delete(Self.refreshTokenKey)
        keychain.delete(Self.emailKey)
        accessToken = nil
        accessTokenExpiry = .distantPast
        email = nil
        isSignedIn = false
    }

    private func authorized(_ request: URLRequest, token: String) -> URLRequest {
        var request = request
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func checked(_ data: Data, _ response: HTTPURLResponse) throws -> Data {
        guard (200 ..< 300).contains(response.statusCode) else {
            struct APIError: Decodable { struct Body: Decodable { let message: String? }; let error: Body? }
            let message = (try? JSONDecoder().decode(APIError.self, from: data))?.error?.message
            throw GoogleFailure.answered(status: response.statusCode, message: message ?? "no reason given")
        }
        return data
    }
}
