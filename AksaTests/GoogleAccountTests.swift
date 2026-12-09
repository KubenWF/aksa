import Foundation
import Testing
@testable import Aksa

/// Answers requests from a list, and remembers what was sent.
final class FakeGoogle: HTTPClient, @unchecked Sendable {
    typealias Answer = (status: Int, body: String)

    private let lock = NSLock()
    private var answers: [Answer]
    private(set) var sent: [URLRequest] = []

    init(_ answers: [Answer]) { self.answers = answers }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let answer = lock.withLock {
            sent.append(request)
            return answers.isEmpty ? (status: 500, body: "{}") : answers.removeFirst()
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: answer.status, httpVersion: nil, headerFields: nil)!
        return (Data(answer.body.utf8), response)
    }

    var sentPaths: [String] { lock.withLock { sent.map { $0.url?.path() ?? "" } } }
}

@MainActor
struct GoogleAccountTests {
    let client = GoogleOAuth.Client(id: "123-abc.apps.googleusercontent.com")!
    /// Each test keeps its login apart from the app's and the other tests'.
    let keychain = Keychain(service: "com.baqsylabs.aksa.tests.\(UUID().uuidString)")

    static let idToken = "h.\(GoogleOAuth.base64URL(Data(#"{"email":"someone@example.com"}"#.utf8))).s"
    static let signedIn: FakeGoogle.Answer = (200, #"{"access_token":"a1","expires_in":3600,"refresh_token":"r1","id_token":"\#(idToken)"}"#)

    func account(_ fake: FakeGoogle, now: @escaping () -> Date = { .now }) -> GoogleAccount {
        GoogleAccount(client: client, http: fake, keychain: keychain, now: now)
    }

    /// Plays Google's sign-in page: answers with the state it was given.
    func signIn(_ account: GoogleAccount) async throws {
        try await account.signIn { url, scheme in
            let state = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "state" }?.value ?? ""
            return URL(string: "\(scheme):/oauthredirect?code=c1&state=\(state)")!
        }
    }

    @Test func keepsTheLoginAfterSigningIn() async throws {
        let fake = FakeGoogle([Self.signedIn])
        try await signIn(account(fake))
        defer { keychain.delete("refreshToken"); keychain.delete("email") }

        let reopened = account(FakeGoogle([]))
        #expect(reopened.isSignedIn)
        #expect(reopened.email == "someone@example.com")
    }

    @Test func refreshesAnExpiredAccessToken() async throws {
        var clock = Date.now
        let fake = FakeGoogle([Self.signedIn, (200, "{}"), (200, #"{"access_token":"a2","expires_in":3600}"#), (200, "{}")])
        let account = account(fake, now: { clock })
        try await signIn(account)
        defer { keychain.delete("refreshToken"); keychain.delete("email") }

        _ = try await account.send(URLRequest(url: URL(string: "https://www.googleapis.com/one")!))
        clock = clock.addingTimeInterval(3600)
        _ = try await account.send(URLRequest(url: URL(string: "https://www.googleapis.com/two")!))

        #expect(fake.sentPaths == ["/token", "/one", "/token", "/two"])
        #expect(fake.sent[1].value(forHTTPHeaderField: "Authorization") == "Bearer a1")
        #expect(fake.sent[3].value(forHTTPHeaderField: "Authorization") == "Bearer a2")
    }

    @Test func triesOnceMoreWhenGoogleRejectsTheToken() async throws {
        let fake = FakeGoogle([Self.signedIn, (401, "{}"), (200, #"{"access_token":"a2","expires_in":3600}"#), (200, "ok")])
        let account = account(fake)
        try await signIn(account)
        defer { keychain.delete("refreshToken"); keychain.delete("email") }

        let data = try await account.send(URLRequest(url: URL(string: "https://www.googleapis.com/x")!))
        #expect(String(decoding: data, as: UTF8.self) == "ok")
    }

    @Test func signsOutWhenGoogleTakesTheLoginBack() async throws {
        var clock = Date.now
        let fake = FakeGoogle([Self.signedIn, (400, #"{"error":"invalid_grant"}"#)])
        let account = account(fake, now: { clock })
        try await signIn(account)
        clock = clock.addingTimeInterval(3600)

        await #expect(throws: GoogleFailure.signedOut) {
            try await account.send(URLRequest(url: URL(string: "https://www.googleapis.com/x")!))
        }
        #expect(!account.isSignedIn)
        #expect(keychain.read("refreshToken") == nil)
    }

    @Test func signingOutForgetsTheLoginAndRevokesIt() async throws {
        let fake = FakeGoogle([Self.signedIn, (200, "")])
        let account = account(fake)
        try await signIn(account)

        await account.signOut()
        #expect(!account.isSignedIn)
        #expect(account.email == nil)
        #expect(keychain.read("refreshToken") == nil)
        #expect(fake.sentPaths.last == "/revoke")
    }
}
