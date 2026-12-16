#if DEBUG
    import BufferSnapCore
    import OSLog
    import UIKit

    /// A made-up picture for `-samplePicture YES`, to try sending one without a camera or a share. It comes in through
    /// the inbox, like a real one, and only Debug builds have it.
    enum SamplePicture {
        static func capture(in environment: AppEnvironment) async {
            do {
                let writer = try await environment.mediaInbox.start(from: .camera, at: .now)
                try writer.add(jpeg, fileExtension: "jpg")
                try writer.complete(at: .now)
                await environment.takeInMedia()
            } catch {
                Logger().error("Can't add the sample picture: \(String(describing: type(of: error)), privacy: .public)")
            }
        }

        /// The same sun over a hill as the mocked account's, at a size a camera could have taken.
        private static var jpeg: Data {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let size = CGSize(width: 1600, height: 1600)
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                UIImage(data: MockAvatarPicture.png)?.draw(in: CGRect(origin: .zero, size: size))
            }
            return image.jpegData(compressionQuality: 0.9) ?? Data()
        }
    }
#endif
