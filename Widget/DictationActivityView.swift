import AppIntents
import BufferSnapCore
import SwiftUI

/// The dictation's Live Activity on the Lock Screen: what's happening, the words so far and, only while listening, how
/// long it's been listening and Stop.
struct DictationActivityView: View {
    let status: DictationStatus
    /// Freezes the timer at this time, for snapshots. Live, the system keeps it going.
    var timerPausedAt: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                DictationTitle(status: status)
                    .font(.inter(.headline, weight: .bold))
                Spacer(minLength: 0)
                if status.isListening {
                    DictationTimer(status: status, pausedAt: timerPausedAt)
                        .font(.inter(.headline, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    DictationStopButton()
                }
            }
            status.detail
                .font(.inter(.body))
                .foregroundStyle(status.words.isEmpty ? Theme.muted : Theme.ink)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
    }
}

/// What's happening, with its symbol.
struct DictationTitle: View {
    let status: DictationStatus

    var body: some View {
        Label {
            Text(status.title)
        } icon: {
            Image(systemName: status.symbolName)
        }
        .foregroundStyle(status.tint)
    }
}

/// How long it's been listening. It stops by itself at the time limit, when listening does. Only listening shows it: a
/// timer that kept going after "Saved" was a bug the #57 spike found.
struct DictationTimer: View {
    let status: DictationStatus
    var pausedAt: Date?

    var body: some View {
        Text(
            timerInterval: status.startedAt...status.endsAt,
            pauseTime: pausedAt,
            countsDown: false,
            showsHours: false
        )
        .monospacedDigit()
        .multilineTextAlignment(.trailing)
        .frame(width: 44)
    }
}

/// Stops listening. It needs no passcode.
///
/// It's an icon because the Dynamic Island's trailing region, which it shares with the timer, is too narrow for the
/// word: "Stop" wrapped there as "Sto / p". The label stays "Stop" for VoiceOver, and the circle is over 44 points, so
/// it's as easy to hit as the word was. Tomato with an ink outline and an ink icon, never white on Tomato.
struct DictationStopButton: View {
    var body: some View {
        Button(intent: StopDictationIntent()) {
            Label("Stop", systemImage: "stop.fill")
                .labelStyle(.iconOnly)
                .font(.inter(.headline, weight: .bold))
                .foregroundStyle(Theme.onColor)
                .frame(width: 46, height: 46)
                .background {
                    OutlinedShape(shape: Circle(), fill: Theme.tomato)
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

extension DictationStatus {
    var title: LocalizedStringResource {
        switch phase {
        case .listening:
            "Listening"
        case .finishing:
            "Finishing…"
        case .saved:
            "Saved"
        case .nothingHeard:
            "Nothing heard"
        case .needsPermission:
            "Can't listen yet"
        case .couldNotListen:
            "Couldn't listen"
        case .couldNotSave:
            "Couldn't save"
        }
    }

    /// The words as they were heard, or what to do about it when there are none to show.
    var detail: Text {
        switch phase {
        case .listening, .finishing, .saved:
            if words.isEmpty {
                Text("Say your idea")
            } else {
                Text(verbatim: words)
            }
        case .nothingHeard:
            Text("Nothing was saved.")
        case .needsPermission:
            Text("Open BufSnap to allow the microphone and speech recognition, or turn them on in Settings.")
        case .couldNotListen:
            Text("Try again in a moment.")
        case .couldNotSave:
            Text("Open BufSnap and try again.")
        }
    }

    var symbolName: String {
        switch phase {
        case .listening, .finishing:
            "mic.fill"
        case .saved:
            "checkmark.circle.fill"
        case .nothingHeard:
            "mic.slash"
        case .needsPermission, .couldNotListen, .couldNotSave:
            "exclamationmark.circle"
        }
    }

    var tint: Color {
        switch phase {
        case .listening, .needsPermission, .couldNotListen, .couldNotSave:
            Theme.tomatoText
        case .finishing, .nothingHeard:
            Theme.muted
        case .saved:
            Theme.saved
        }
    }
}
