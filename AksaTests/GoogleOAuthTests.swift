import Foundation
import Testing
@testable import Aksa

struct GoogleOAuthTests {
    let client = GoogleOAuth.Client(id: "123-abc.apps.googleusercontent.com")!

    @Test func turnsTheClientIDAroundForTheRedirect() {
        #expect(client.redirectScheme == "com.googleusercontent.apps.123-abc")
        #expect(client.redirectURI == "com.googleusercontent.apps.123-abc:/oauthredirect")
    }

    @Test(arguments: ["", "  ", "$(GOOGLE_CLIENT_ID)", "123-abc", ".apps.googleusercontent.com"])
    func refusesWhatIsNotAnIOSClientID(id: String) {
        #expect(GoogleOAuth.Client(id: id) == nil)
    }

    /// The example in RFC 7636, appendix B.
    @Test func hashesTheVerifierAsTheStandardSays() {
        let pkce = GoogleOAuth.PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        #expect(pkce.challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    @Test func makesVerifiersOfAllowedLengthAndLetters() {
        let verifier = GoogleOAuth.PKCE.random().verifier
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        #expect((43 ... 128).contains(verifier.count))
        #expect(verifier.unicodeScalars.allSatisfy(allowed.contains))
        #expect(verifier != GoogleOAuth.PKCE.random().verifier)
    }

    @Test func asksForTheCodeWithEverythingGoogleNeeds() throws {
        let pkce = GoogleOAuth.PKCE(verifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        let url = GoogleOAuth.authorizationURL(client: client, pkce: pkce, state: "s1")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let value = { (name: String) in items.first { $0.name == name }?.value }
        #expect(url.host() == "accounts.google.com")
        #expect(value("client_id") == client.id)
        #expect(value("redirect_uri") == client.redirectURI)
        #expect(value("response_type") == "code")
        #expect(value("code_challenge") == pkce.challenge)
        #expect(value("code_challenge_method") == "S256")
        #expect(value("state") == "s1")
        #expect(value("scope")?.contains("https://www.googleapis.com/auth/calendar.events") == true)
    }

    @Test func readsTheCodeFromTheAnswer() throws {
        let callback = URL(string: "com.googleusercontent.apps.123-abc:/oauthredirect?state=s1&code=4/xyz")!
        #expect(try GoogleOAuth.code(from: callback, expectedState: "s1") == "4/xyz")
    }

    @Test func refusesAnAnswerToAnotherSignIn() {
        let callback = URL(string: "com.googleusercontent.apps.123-abc:/oauthredirect?state=other&code=4/xyz")!
        #expect(throws: GoogleOAuth.Failure.stateMismatch) {
            try GoogleOAuth.code(from: callback, expectedState: "s1")
        }
    }

    @Test func passesOnARefusal() {
        let callback = URL(string: "com.googleusercontent.apps.123-abc:/oauthredirect?error=access_denied&state=s1")!
        #expect(throws: GoogleOAuth.Failure.refused("access_denied")) {
            try GoogleOAuth.code(from: callback, expectedState: "s1")
        }
    }

    @Test func sendsTheCodeAndVerifierWithoutASecret() throws {
        let pkce = GoogleOAuth.PKCE(verifier: "v")
        let request = GoogleOAuth.exchangeRequest(client: client, code: "4/a b", pkce: pkce)
        let body = String(decoding: try #require(request.httpBody), as: UTF8.self)
        #expect(request.httpMethod == "POST")
        #expect(body.contains("code=4%2Fa%20b"))
        #expect(body.contains("code_verifier=v"))
        #expect(body.contains("grant_type=authorization_code"))
        #expect(!body.contains("client_secret"))
    }

    @Test func readsTheEmailFromTheIDToken() {
        let payload = GoogleOAuth.base64URL(Data(#"{"email":"someone@example.com","sub":"1"}"#.utf8))
        #expect(GoogleOAuth.email(fromIDToken: "header.\(payload).signature") == "someone@example.com")
        #expect(GoogleOAuth.email(fromIDToken: "not a token") == nil)
    }
}
