import CryptoKit
import Foundation

/// Google's sign-in for an app on a phone: the address the sign-in sheet opens, the answer it
/// returns, and the requests that turn that answer into tokens. No network here, so all of it is
/// tested.
enum GoogleOAuth {
    static let authorizationEndpoint = URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    static let tokenEndpoint = URL(string: "https://oauth2.googleapis.com/token")!
    static let revokeEndpoint = URL(string: "https://oauth2.googleapis.com/revoke")!

    /// The email to show who is signed in, the events, and the list of calendars.
    static let scopes = [
        "openid",
        "email",
        "https://www.googleapis.com/auth/calendar.events",
        "https://www.googleapis.com/auth/calendar.calendarlist.readonly",
    ]

    /// An iOS client from Google Cloud. It has no secret: Google answers it at an address made
    /// from its own ID turned around.
    struct Client: Equatable, Sendable {
        let id: String

        private static let idSuffix = ".apps.googleusercontent.com"

        /// Nil for anything that is not an iOS client ID, such as the empty value of a build
        /// without one.
        init?(id: String) {
            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasSuffix(Self.idSuffix), trimmed.count > Self.idSuffix.count else { return nil }
            self.id = trimmed
        }

        /// "123-abc.apps.googleusercontent.com" becomes "com.googleusercontent.apps.123-abc".
        var redirectScheme: String {
            id.split(separator: ".").reversed().joined(separator: ".")
        }

        var redirectURI: String { "\(redirectScheme):/oauthredirect" }
    }

    /// The proof that the app finishing a sign-in is the one that started it (RFC 7636).
    struct PKCE: Sendable {
        let verifier: String

        static let verifierBytes = 32

        var challenge: String {
            base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        }

        static func random() -> PKCE {
            PKCE(verifier: randomText())
        }
    }

    enum Failure: LocalizedError, Equatable {
        case stateMismatch
        case refused(String)
        case noCode

        var errorDescription: String? {
            switch self {
            case .stateMismatch: "The sign-in answer did not match. Try again."
            case let .refused(reason): "Google refused the sign-in: \(reason)."
            case .noCode: "Google did not finish the sign-in. Try again."
            }
        }
    }

    /// What the token address returns. Google sends a refresh token only after a sign-in.
    struct Tokens: Decodable, Sendable {
        let accessToken: String
        let expiresIn: Int
        let refreshToken: String?
        let idToken: String?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case expiresIn = "expires_in"
            case refreshToken = "refresh_token"
            case idToken = "id_token"
        }
    }

    /// What the token address returns instead when it refuses.
    struct ErrorAnswer: Decodable, Sendable {
        let error: String
        let errorDescription: String?

        enum CodingKeys: String, CodingKey {
            case error
            case errorDescription = "error_description"
        }

        /// The refresh token expired or was taken back: only a new sign-in helps.
        var needsSignIn: Bool { error == "invalid_grant" }
    }

    static func randomText() -> String {
        var bytes = [UInt8](repeating: 0, count: PKCE.verifierBytes)
        for index in bytes.indices { bytes[index] = UInt8.random(in: .min ... .max) }
        return base64URL(Data(bytes))
    }

    static func authorizationURL(client: Client, pkce: PKCE, state: String) -> URL {
        var components = URLComponents(url: authorizationEndpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: client.id),
            URLQueryItem(name: "redirect_uri", value: client.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes.joined(separator: " ")),
            URLQueryItem(name: "code_challenge", value: pkce.challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            // Asks again on each sign-in, so a new refresh token always comes back.
            URLQueryItem(name: "prompt", value: "consent"),
        ]
        return components.url!
    }

    /// The code in the address Google sends the sign-in sheet back to.
    static func code(from callback: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in items.first { $0.name == name }?.value }
        if let error = value("error") { throw Failure.refused(error) }
        guard value("state") == expectedState else { throw Failure.stateMismatch }
        guard let code = value("code"), !code.isEmpty else { throw Failure.noCode }
        return code
    }

    static func exchangeRequest(client: Client, code: String, pkce: PKCE) -> URLRequest {
        formRequest(tokenEndpoint, [
            "client_id": client.id,
            "code": code,
            "code_verifier": pkce.verifier,
            "grant_type": "authorization_code",
            "redirect_uri": client.redirectURI,
        ])
    }

    static func refreshRequest(client: Client, refreshToken: String) -> URLRequest {
        formRequest(tokenEndpoint, [
            "client_id": client.id,
            "grant_type": "refresh_token",
            "refresh_token": refreshToken,
        ])
    }

    static func revokeRequest(token: String) -> URLRequest {
        formRequest(revokeEndpoint, ["token": token])
    }

    /// The email inside the ID token Google returns with a sign-in. The token came straight from
    /// Google over HTTPS, so it is read, not verified.
    static func email(fromIDToken token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count == 3, let payload = data(base64URL: String(parts[1])) else { return nil }
        struct Claims: Decodable { let email: String? }
        return (try? JSONDecoder().decode(Claims.self, from: payload))?.email
    }

    // MARK: Encoding

    private static let formAllowed = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func formBody(_ fields: [String: String]) -> String {
        fields.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: formAllowed) ?? "")" }
            .joined(separator: "&")
    }

    private static func formRequest(_ url: URL, _ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(formBody(fields).utf8)
        return request
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func data(base64URL text: String) -> Data? {
        var base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }
}
