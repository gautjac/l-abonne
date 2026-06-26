import UIKit

/// Image helpers: normalize orientation, downscale for the API, JPEG-encode. Dependency-free
/// (UIKit / CoreGraphics only).
enum ImageWork {
    /// Redraw upright (strip EXIF orientation) so the model reads the receipt the right way up.
    static func upright(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    /// Downscale so the longest edge is at most `maxEdge`, preserving aspect. Receipts read
    /// fine at 1600px and stay light on the wire.
    static func downscaled(_ image: UIImage, maxEdge: CGFloat = 1600) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxEdge else { return image }
        let scale = maxEdge / longest
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    /// Encode JPEG at a quality good enough for reading text but light on the wire.
    static func jpeg(_ image: UIImage, quality: CGFloat = 0.85) -> Data? {
        image.jpegData(compressionQuality: quality)
    }

    /// Convenience: upright → downscale → JPEG, ready for the receipt parser.
    static func prepared(_ image: UIImage) -> Data? {
        jpeg(downscaled(upright(image)))
    }
}
