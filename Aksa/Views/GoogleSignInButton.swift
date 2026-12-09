import AuthenticationServices
import SwiftUI

/// Opens Google's sign-in page in Apple's sign-in sheet. The sheet keeps no cookies, so iOS does
/// not ask to share them with Google first.
struct GoogleSignInButton: View {
    @Environment(GoogleAccount.self) private var google
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var signingIn = false
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(signingIn ? "Signing in…" : "Sign in with Google", action: signIn)
                .buttonStyle(BlockButtonStyle())
                .disabled(signingIn || google.client == nil)
            if google.client == nil {
                Footnote("This build has no Google client ID. It goes in Local.xcconfig on the Mac.")
            }
            if let failure {
                Footnote(failure)
            }
        }
    }

    private func signIn() {
        signingIn = true
        failure = nil
        Task {
            defer { signingIn = false }
            do {
                try await google.signIn { url, scheme in
                    try await webAuthenticationSession.authenticate(
                        using: url, callbackURLScheme: scheme, preferredBrowserSession: .ephemeral
                    )
                }
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}
