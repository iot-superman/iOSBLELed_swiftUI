import UIKit

/// 把每個 Swift Character 畫成 16×16 黑白點陣，再輸出 Arduino 使用的 32 bytes。
enum GlyphRenderer {
    static let side = 16

    static func render(text: String) -> [[UInt8]] {
        Array(text.prefix(LEDProtocol.maximumCharacters)).map(render(character:))
    }

    static func render(character: Character) -> [UInt8] {
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            let value = String(character) as NSString
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 17, weight: .regular),
                .foregroundColor: UIColor.black,
                .paragraphStyle: paragraph
            ]
            let measured = value.size(withAttributes: attributes)
            let rect = CGRect(
                x: (CGFloat(side) - measured.width) / 2,
                y: (CGFloat(side) - measured.height) / 2 - 1,
                width: measured.width,
                height: measured.height
            )
            value.draw(in: rect, withAttributes: attributes)
        }

        guard let cgImage = image.cgImage else { return Array(repeating: 0, count: 32) }
        var pixels = [UInt8](repeating: 255, count: side * side)
        guard let context = CGContext(
            data: &pixels, width: side, height: side,
            bitsPerComponent: 8, bytesPerRow: side,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return Array(repeating: 0, count: 32) }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))

        var output = [UInt8]()
        output.reserveCapacity(32)
        for y in 0..<side {
            var row: UInt16 = 0
            for x in 0..<side where pixels[y * side + x] < 128 {
                row |= UInt16(1 << (15 - x))
            }
            output.append(UInt8((row >> 8) & 0xFF))
            output.append(UInt8(row & 0xFF))
        }
        return output
    }
}
