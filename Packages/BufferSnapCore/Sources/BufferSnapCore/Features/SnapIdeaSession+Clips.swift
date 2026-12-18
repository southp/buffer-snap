import Foundation

/// The shutter, and the clips it records: `docs/decisions/190-record-clips-in-snap.md`.
extension SnapIdeaSession {
    public enum ShotKind: Sendable, Equatable {
        case picture
        /// `duration` is in seconds.
        case clip(duration: TimeInterval)
    }

    /// The clip under way.
    public enum Recording: Sendable, Equatable {
        /// Held long enough, and waiting for the camera to record.
        case starting
        case recording(since: Date)
        /// Let go, and waiting for the camera to finish the file.
        case stopping

        /// How long it's recorded at `date`, in seconds, up to the limit, or `nil` unless it's recording.
        public func seconds(at date: Date) -> TimeInterval? {
            guard case .recording(let since) = self else {
                return nil
            }
            return min(max(date.timeIntervalSince(since), 0), CameraClip.maxDuration)
        }
    }

    /// A finger came down on the shutter. Held for `holdToRecord`, it records a clip. Let go sooner, it takes a picture
    /// then, as a button would, so a picture takes no longer than it did before there were clips.
    public func pressShutter() {
        guard canTakePicture, !isShutterPressed else {
            return
        }
        isShutterPressed = true
        isHold = false
        holding = Task { [holdToRecord] in
            do {
                try await Task.sleep(for: holdToRecord)
            } catch {
                return
            }
            if isShutterPressed {
                isHold = true
                startRecording()
            }
        }
    }

    /// The finger was lifted: a picture after a tap, or the end of the clip after a hold.
    public func releaseShutter() {
        guard isShutterPressed else {
            return
        }
        isShutterPressed = false
        holding?.cancel()
        holding = nil
        if recording != nil {
            stopRecording()
        } else if !isHold {
            takePicture()
        }
        // Otherwise the clip already stopped by itself, at its limit, or only asked about the microphone.
    }

    /// The touch was taken away, such as by a call or iOS's question about the microphone: no picture, and the clip
    /// under way ends, and is kept.
    public func cancelShutter() {
        guard isShutterPressed else {
            return
        }
        isShutterPressed = false
        holding?.cancel()
        holding = nil
        if recording != nil {
            takesPictureIfShort = false
            stopRecording()
        }
    }

    /// Starts a clip. The shutter's hold does this, and VoiceOver, which can't hold, has an action for it.
    ///
    /// The first time, if nobody was asked about the microphone yet, this only asks, so that opening the camera never
    /// does (`docs/decisions/165-camera-from-the-control.md`: one question at a time).
    public func startRecording() {
        guard canTakePicture, !isAskingForMicrophone else {
            return
        }
        notice = nil
        recording = .starting
        takesPictureIfShort = true
        recordingTask = Task {
            await record()
        }
    }

    /// Ends the clip under way, which is kept, however it started.
    public func stopRecording() {
        guard let recording, recording != .stopping else {
            return
        }
        self.recording = .stopping
        // Otherwise `record()` hasn't told the camera yet, and does now.
        if isCameraRecording {
            Task { [camera] in
                await camera.stopRecording()
            }
        }
    }

    private func record() async {
        let microphone = await camera.microphonePermission()
        if microphone == .undetermined {
            recording = nil
            isAskingForMicrophone = true
            _ = await camera.requestMicrophonePermission()
            isAskingForMicrophone = false
            return
        }
        // Let go before the camera was even told: that was a tap.
        guard recording == .starting, !isEnding else {
            recording = nil
            if takesPictureIfShort {
                takePicture()
            }
            return
        }
        let withSound = microphone == .granted
        if !withSound && !hasSaidNoSound {
            hasSaidNoSound = true
            notice = .noSound
        }
        let events = await camera.record(withSound: withSound)
        isCameraRecording = true
        if recording == .stopping {
            await camera.stopRecording()
        }
        var clip: CameraClip?
        var hasStarted = false
        do {
            for try await event in events {
                switch event {
                case .started:
                    hasStarted = true
                    if recording == .starting {
                        recording = .recording(since: now())
                    }
                case .finished(let finished):
                    clip = finished
                }
            }
        } catch {
            log(error, "The camera gave no clip")
        }
        isCameraRecording = false
        // Let go before the camera recorded anything: that was a tap, also if no file came of it.
        let wasTap = !hasStarted && recording == .stopping
        recording = nil
        keep(clip, wasTap: wasTap)
    }

    private func keep(_ clip: CameraClip?, wasTap: Bool) {
        guard let clip else {
            if wasTap {
                takePictureIfShort()
            } else {
                notice = .clipNotRecorded
            }
            return
        }
        guard clip.duration >= CameraClip.shortest else {
            Self.delete(clip.url)
            takePictureIfShort()
            return
        }
        lastID += 1
        let id = lastID
        shots.append(Shot(id: id, kind: .clip(duration: clip.duration), state: .saving))
        enqueue {
            await self.save(clip, as: id)
        }
    }

    private func takePictureIfShort() {
        if takesPictureIfShort {
            takePicture()
        }
    }

    // MARK: Saving a clip

    private func save(_ clip: CameraClip, as id: Shot.ID) async {
        do {
            // A clone, on the same volume, so it takes no time and no room even for a long clip.
            let file = try await Self.add(copying: clip.url, to: try await startedWriter())
            files[id] = file
            let thumbnail = await MediaThumbnail.data(for: file.url, kind: .video)
            if let index = shots.firstIndex(where: { $0.id == id }) {
                shots[index] = Shot(id: id, kind: shots[index].kind, state: .saved(thumbnail: thumbnail))
            }
        } catch {
            log(error, "Can't save a clip")
            lose(id, saying: .clipNotSaved)
        }
        Self.delete(clip.url)
    }

    private nonisolated static func add(
        copying url: URL, to writer: any MediaInboxWriter
    ) async throws -> InboxFile {
        try writer.add(copying: url)
    }

    /// The camera's own file, once the inbox has its copy, or once it's not wanted.
    private nonisolated static func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}
