import BufferSnapCore
import SwiftUI

/// The top of the list while a picture or video waits and the sign-in there is can't upload it: says what would help,
/// that text isn't affected, how the last try went, and offers to sign in again
/// (`docs/decisions/162-ask-when-a-picture-waits.md`).
struct SignInAgainRow: View {
    let prompt: AppModel.SignInPrompt
    /// Called when the user taps the button.
    let onSignInAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Badge {
                    Image(systemName: "photo")
                        .font(.inter(.subheadline, weight: .bold))
                }
                .accessibilityHidden(true)
                Text("Pictures and videos are waiting")
                    .font(.inter(.headline, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
            Text(
                """
                To send them, sign in to Buffer again and allow BufSnap to upload files. Ideas with only text still \
                send.
                """
            )
            .font(.inter(.subheadline))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
            if let notice = prompt.notice {
                SignInNoticeLabel(notice: notice, isSignedIn: true)
            }
            Button(action: onSignInAgain) {
                Text("Sign in again")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.paperInkPrimary)
            .disabled(prompt.isSigningIn)
            SignInEmailHint()
        }
    }
}
