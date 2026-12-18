#if DEBUG
    import AVFoundation
    import BufferSnapCore
    import SwiftUI
    import UIKit

    /// What the simulator's stand-in for a camera sees: a sun that crosses the sky over a hill, plainly not a photo.
    /// It moves, so each picture looks different.
    enum MockCameraScene {
        static let size = CGSize(width: 900, height: 1200)

        /// Takes a moment, as a camera does, so a picture being saved can be seen.
        static func picture(_ position: CameraPosition) async throws -> CameraPicture {
            let taken = Date.now
            try await Task.sleep(for: .milliseconds(350))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.9) {
                draw(in: $0.cgContext, size: size, at: taken, position: position)
            }
            return CameraPicture(data: image, fileExtension: "jpg")
        }

        /// A real movie of the scene, as it moved over the `seconds` just recorded, so the strip and the list show
        /// a clip as they would an iPhone's: its first frame and its length. Small and silent, for the simulator.
        static func clip(_ position: CameraPosition, seconds: TimeInterval) async throws -> CameraClip {
            let url = FileManager.default.temporaryDirectory.appending(path: "Clip-\(UUID().uuidString).mov")
            let width = 240
            let height = 320
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
            let input = AVAssetWriterInput(
                mediaType: .video,
                outputSettings: [
                    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
                ]
            )
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: input,
                sourcePixelBufferAttributes: [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                    kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
                ]
            )
            writer.add(input)
            guard writer.startWriting() else {
                throw CameraError.noClip
            }
            writer.startSession(atSourceTime: .zero)
            let framesPerSecond = 10
            let started = Date.now.addingTimeInterval(-seconds)
            for frame in 0..<max(Int(seconds * Double(framesPerSecond)), 1) {
                while !input.isReadyForMoreMediaData {
                    try await Task.sleep(for: .milliseconds(5))
                }
                let offset = Double(frame) / Double(framesPerSecond)
                guard
                    let buffer = pixelBuffer(from: adaptor, at: started.addingTimeInterval(offset), position: position),
                    adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 10))
                else {
                    throw CameraError.noClip
                }
            }
            input.markAsFinished()
            writer.endSession(atSourceTime: CMTime(seconds: seconds, preferredTimescale: 600))
            await writer.finishWriting()
            guard writer.status == .completed else {
                throw CameraError.noClip
            }
            return CameraClip(url: url, duration: seconds)
        }

        private static func pixelBuffer(
            from adaptor: AVAssetWriterInputPixelBufferAdaptor, at date: Date, position: CameraPosition
        ) -> CVPixelBuffer? {
            var made: CVPixelBuffer?
            guard let pool = adaptor.pixelBufferPool,
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let buffer = made
            else {
                return nil
            }
            CVPixelBufferLockBaseAddress(buffer, [])
            defer {
                CVPixelBufferUnlockBaseAddress(buffer, [])
            }
            let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
            guard
                let context = CGContext(
                    data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                    bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
                )
            else {
                return nil
            }
            // The scene is drawn from the top, as UIKit draws.
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            draw(in: context, size: size, at: date, position: position)
            return buffer
        }

        static func draw(in context: CGContext, size: CGSize, at date: Date, position: CameraPosition) {
            let isBack = position == .back
            // Crosses in 12 seconds.
            let progress = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 12) / 12
            let sky = isBack ? UIColor(red: 0.53, green: 0.78, blue: 0.93, alpha: 1) : .systemIndigo
            fill(CGRect(origin: .zero, size: size), with: sky, in: context)
            let sun = size.width * 0.24
            let height = size.height * (0.34 - 0.2 * sin(progress * .pi))
            context.setFillColor(UIColor(red: 1, green: 0.8, blue: 0.25, alpha: 1).cgColor)
            context.fillEllipse(
                in: CGRect(x: (size.width + sun) * progress - sun, y: height, width: sun, height: sun))
            context.setFillColor(UIColor(red: 0.35, green: 0.68, blue: 0.4, alpha: 1).cgColor)
            context.fillEllipse(
                in: CGRect(x: -size.width * 0.3, y: size.height * 0.6, width: size.width * 1.7, height: size.height))
        }

        private static func fill(_ rect: CGRect, with color: UIColor, in context: CGContext) {
            context.setFillColor(color.cgColor)
            context.fill(rect)
        }
    }

    /// The same scene, live.
    private struct MockViewfinder: View {
        let camera: MockCamera
        @State private var position = CameraPosition.back

        var body: some View {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    context.withCGContext {
                        MockCameraScene.draw(in: $0, size: size, at: timeline.date, position: position)
                    }
                }
            }
            .task {
                while !Task.isCancelled {
                    position = await camera.position ?? position
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
        }
    }

    extension SnapCamera {
        static func mock(permission: CameraPermission) -> SnapCamera {
            let camera = MockCamera(permission: permission) { _, position in
                try await MockCameraScene.picture(position)
            } clip: { _, position, seconds in
                try await MockCameraScene.clip(position, seconds: seconds)
            }
            return SnapCamera(camera: camera) {
                AnyView(MockViewfinder(camera: camera))
            }
        }
    }
#endif
