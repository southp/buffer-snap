import BufferSnapCore
import SwiftUI

/// The list of captures, grouped by batch, under whether everything reached Buffer and Sync now. With swipe-to-delete,
/// "Send now" on the open batch, Resend on failed ones, Clear Submitted, what went wrong last, and an empty state.
///
/// Stateless: it renders the batches it's given and forwards what's tapped, so snapshot tests can show any state
/// without loading anything. `CaptureListScreen` feeds it from `CaptureListModel`.
struct CaptureListView: View {
    /// The batches to show, in display order (newest first).
    let batches: [CaptureBatch]
    /// Whether the captures have been read. Until then the list stays blank rather than say that there are none.
    let hasLoaded: Bool
    /// The moment relative timestamps count from.
    let now: Date
    /// Whether everything reached Buffer.
    let syncStatus: SyncStatus
    /// Whether a Sync now is running.
    let isSyncing: Bool
    /// What the list couldn't do last, if anything.
    let problem: CaptureListModel.Problem?
    /// What to draw for each picture or video right now.
    let thumbnail: (CaptureMedia) -> ThumbnailLoader.Thumbnail
    /// Called with a capture's pictures and videos when its row comes on screen, to load their thumbnails.
    let onShowMedia: ([CaptureMedia]) async -> Void
    /// How far the files of each batch that's uploading right now are. A batch that isn't here says it's waiting, also
    /// if it waits for a connection or its turn.
    let uploads: [CaptureBatch.ID: UploadProgress]
    /// Called when the user asks to send everything that can go.
    let onSyncNow: () -> Void
    /// Called when the user deletes a capture.
    let onDelete: (Capture) -> Void
    /// Called when the user asks to send the open batch without waiting.
    let onSendNow: () -> Void
    /// Called when the user asks to send a failed batch again.
    let onResend: (CaptureBatch) -> Void
    /// How many ideas Clear Submitted would remove. The button shows only above zero.
    let clearableIdeaCount: Int
    /// Called once the user has confirmed clearing everything submitted.
    let onClearSubmitted: () -> Void
    /// Called when the user asks for the batching setting.
    let onShowBatchingSettings: () -> Void
    /// The appearance the account menu's Appearance submenu checks.
    let appearance: Appearance
    /// Called when the user chooses an appearance in the account menu.
    let onChooseAppearance: (Appearance) -> Void
    /// Called when the user asks how to add Dictate an Idea, from the menu or the empty state.
    let onShowAddDictationGuide: () -> Void
    /// The version and build at the bottom of the account menu.
    let appVersion: AppVersion
    /// Where the account menu's Report a Problem goes.
    let reportProblemURL: URL
    /// Where the account menu's Source Code on GitHub goes.
    let sourceCodeURL: URL
    /// What the sign-in row shows while nobody is signed in, or `nil` while someone is.
    let signInPrompt: AppModel.SignInPrompt?
    /// Who's signed in, for the chip's initials and the menu's header, or `nil` while nobody is or Buffer hasn't said.
    let account: BufferAccount?
    /// The account's picture for the chip, as image bytes, or `nil` for its initials.
    let avatarImage: Data?
    /// Called when the user asks to sign in.
    let onSignIn: () -> Void
    /// Called when the user signs out.
    let onSignOut: () -> Void
    /// What the permission row says while Dictate an Idea can't listen, or `nil` while there's nothing to fix.
    let permissionNotice: DictationNotice?
    /// What the row for pictures and videos that need a new sign-in shows, or `nil` while none do.
    var signInAgainPrompt: AppModel.SignInPrompt?
    /// Called when the user asks to sign in again for those.
    var onSignInAgain: () -> Void = {}

    private var isSignedIn: Bool {
        signInPrompt == nil
    }

    /// Whether anything goes to Buffer right now. Nothing does while signed out, or while someone signs in again, when
    /// what waits is held.
    private var isSending: Bool {
        isSignedIn && signInAgainPrompt?.isSigningIn != true
    }

    var body: some View {
        List {
            Section {
                ScreenTitle("Captures")
            }
            if let signInPrompt {
                Section {
                    SignInPromptRow(prompt: signInPrompt, onSignIn: onSignIn)
                        .cardRow(verticalPadding: 14)
                }
            }
            if let signInAgainPrompt {
                Section {
                    SignInAgainRow(prompt: signInAgainPrompt, onSignInAgain: onSignInAgain)
                        .cardRow(verticalPadding: 14)
                }
            }
            if let permissionNotice {
                Section {
                    PermissionRow(notice: permissionNotice)
                        .cardRow(verticalPadding: 14)
                }
            }
            if showsSyncStatus || problem != nil {
                Section {
                    let rows = (showsSyncStatus ? 1 : 0) + (problem == nil ? 0 : 1)
                    if showsSyncStatus {
                        SyncStatusRow(status: syncStatus, now: now, isSyncing: isSyncing, onSyncNow: onSyncNow)
                            .cardRow(CardPart(index: 0, count: rows))
                    }
                    if let problem {
                        CaptureListProblemRow(problem: problem)
                            .cardRow(CardPart(index: rows - 1, count: rows))
                    }
                }
            }
            // Under any row above it, which it would run into if it floated over the middle of the screen.
            if showsEmptyState && hasRowsAboveEmptyState {
                Section {
                    emptyState
                        .listRowInsets(EdgeInsets(top: 12, leading: 22, bottom: 12, trailing: 22))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            ForEach(batches) { batch in
                Section {
                    let captures = batch.newestFirst
                    ForEach(Array(captures.enumerated()), id: \.element.id) { index, capture in
                        CaptureRow(capture: capture, now: now, thumbnail: thumbnail, onShowMedia: onShowMedia)
                            .cardRow(CardPart(index: index, count: captures.count))
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    onDelete(capture)
                                }
                            }
                    }
                } header: {
                    CaptureBatchHeader(
                        batch: batch,
                        now: now,
                        isSignedIn: isSending,
                        needsSignInAgain: signInAgainPrompt != nil && batch.isWaitingForUploads,
                        uploadProgress: uploads[batch.id],
                        onSendNow: onSendNow
                    ) {
                        onResend(batch)
                    }
                    .paperInkSectionHeader()
                }
            }
        }
        .overlay {
            if showsEmptyState && !hasRowsAboveEmptyState {
                emptyState
                    .padding(.horizontal, 22)
            }
        }
        .paperInkScreen(title: "Captures")
        .toolbar {
            if clearableIdeaCount > 0 {
                ChipToolbarItem(placement: .topBarLeading) {
                    ClearSubmittedButton(ideaCount: clearableIdeaCount, onClear: onClearSubmitted)
                }
            }
            ChipToolbarItem(placement: .topBarTrailing) {
                Menu {
                    AccountMenuItems(
                        appVersion: appVersion,
                        reportProblemURL: reportProblemURL,
                        sourceCodeURL: sourceCodeURL,
                        isSignedIn: isSignedIn,
                        account: account,
                        onShowBatchingSettings: onShowBatchingSettings,
                        appearance: appearance,
                        onChooseAppearance: onChooseAppearance,
                        onShowAddDictationGuide: onShowAddDictationGuide,
                        onSignOut: onSignOut
                    )
                } label: {
                    AccountChipLabel(
                        account: isSignedIn ? account : nil,
                        avatarImage: isSignedIn ? avatarImage : nil
                    )
                }
                // A menu styled as a button keeps the chip in the toolbar, where a custom label lost it.
                .menuStyle(.button)
                .buttonStyle(.paperInkIconChip)
            }
        }
    }

    private var showsSyncStatus: Bool {
        syncStatus != .nothingYet && isSending
    }

    private var showsEmptyState: Bool {
        hasLoaded && batches.isEmpty && problem == nil
    }

    /// The sign-in and permission rows: the empty state goes under them, and floats only on its own. The sync status
    /// never shows with it: with no captures, it's `nothingYet`.
    private var hasRowsAboveEmptyState: Bool {
        signInPrompt != nil || permissionNotice != nil
    }

    /// How to start, the same signed in or not: the offline row already says where ideas go. The name is the control's
    /// and the widget's own, as the system lists it (`Widget/`). Each step is one literal, so it's a localized key and
    /// the Markdown renders. Show Me How, under the first step, opens the How to Add guide.
    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("No captures yet")
                .caveat(.title)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            EmptyStateStep(
                number: 1, text: Text("Add **Dictate an Idea** to Control Center, the Action button or a widget."))
            Button("Show Me How", action: onShowAddDictationGuide)
                .buttonStyle(.paperInkSecondary)
                // Under the step's text, past its number.
                .padding(.leading, 38)
            EmptyStateStep(number: 2, text: Text("Then press it and speak."))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One numbered step of the empty state.
private struct EmptyStateStep: View {
    let number: Int
    let text: Text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Badge(diameter: 26) {
                Text(number, format: .number)
                    .font(.inter(.footnote, weight: .heavy))
            }
            .alignmentGuide(.firstTextBaseline) { dimensions in
                dimensions[VerticalAlignment.center] + 5
            }
            text
                .font(.inter(.body))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
