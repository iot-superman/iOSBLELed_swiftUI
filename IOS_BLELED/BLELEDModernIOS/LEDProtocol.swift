import Foundation

/// 與舊 iOS App 及 Arduino Fix 版完全相容的字幕封包。
enum LEDProtocol {
    static let maximumCharacters = 20
    static let glyphByteCount = 32

    /// 格式：[SetMsg=/AddMsg=][2-byte 大端序長度][32-byte 點陣]。
    static func packets(for glyphs: [[UInt8]]) throws -> [Data] {
        guard !glyphs.isEmpty else { throw ProtocolError.emptyText }
        guard glyphs.count <= maximumCharacters else { throw ProtocolError.tooLong }

        return try glyphs.enumerated().map { index, glyph in
            guard glyph.count == glyphByteCount else { throw ProtocolError.invalidGlyph }
            let command = index == 0 ? "SetMsg=" : "AddMsg="
            var packet = Data(command.utf8)
            let length = UInt16(2 + glyph.count) // 0x0022 = 34，重現舊版協定。
            packet.append(UInt8((length >> 8) & 0xFF))
            packet.append(UInt8(length & 0xFF))
            packet.append(contentsOf: glyph)
            return packet
        }
    }

    enum ProtocolError: LocalizedError {
        case emptyText, tooLong, invalidGlyph
        var errorDescription: String? {
            switch self {
            case .emptyText: return "請先輸入字幕"
            case .tooLong: return "字幕最多 20 個字"
            case .invalidGlyph: return "字型點陣格式錯誤"
            }
        }
    }
}
