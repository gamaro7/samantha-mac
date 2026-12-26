import CoreGraphics
import SamanthaCore
import Vision

public enum PictureText {
    private static let strip = 430.0, overlap = 40.0, margin = 8.0

    private struct Piece {
        let line: PictureLine, across: ClosedRange<Double>, isCut: Bool, sureness: Float
        var rank: (Int, Int, Float, Double) { (isCut ? 0 : 1, Int((across.upperBound - across.lowerBound) / PictureText.margin), sureness, -line.height) }

        func covers(_ other: Piece) -> Bool {
            min(line.top + line.height, other.line.top + other.line.height) - max(line.top, other.line.top) > min(line.height, other.line.height) / 2 && across.overlaps(other.across)
        }
    }

    public static func lines(in picture: CGImage, height: Double) async throws -> [PictureLine] {
        async let plain = pieces(in: picture, height), opposite = pieces(in: inverted(picture), height)
        var kept: [Piece] = []
        for piece in try await (plain + opposite).sorted(by: { $0.rank > $1.rank }) where !kept.contains(where: piece.covers) { kept.append(piece) }
        return inReadingOrder(kept).map(\.line)
    }

    static func writing(in picture: CGImage, on part: CGRect) async throws -> [CGRect] {
        try await DetectTextRectanglesRequest().perform(on: picture).map(\.boundingBox).map {
            CGRect(x: part.minX + $0.origin.x * part.width, y: part.minY + (1 - $0.origin.y - $0.height) * part.height, width: $0.width * part.width, height: $0.height * part.height)
        }
    }

    private static func pieces(in picture: CGImage, _ height: Double) async throws -> [Piece] {
        let scale = Double(picture.height) / height
        var request = RecognizeTextRequest(), pieces: [Piece] = [], start = 0.0
        request.automaticallyDetectsLanguage = true
        while true {
            let size = min(strip, height - start), isLast = start + size >= height
            guard let part = picture.cropping(to: CGRect(x: 0, y: start * scale, width: Double(picture.width), height: size * scale)) else { return pieces }
            for seen in try await request.perform(on: part) {
                guard let text = seen.topCandidates(1).first else { continue }
                let box = seen.boundingBox, top = (1 - box.origin.y - box.height) * size, end = top + box.height * size, left = box.origin.x * Double(picture.width) / scale
                pieces.append(
                    Piece(
                        line: PictureLine(text.string, top: start + top, height: end - top), across: left...left + box.width * Double(picture.width) / scale,
                        isCut: start > 0 && top < margin || !isLast && size - end < margin, sureness: text.confidence))
            }
            if isLast { return pieces }
            start += size - overlap
        }
    }

    private static func inReadingOrder(_ pieces: [Piece]) -> [Piece] {
        var rows: [[Piece]] = []
        for piece in pieces.sorted(by: { $0.line.top < $1.line.top }) {
            if let first = rows.last?.first, piece.line.top - first.line.top < min(first.line.height, piece.line.height) / 2 { rows[rows.count - 1].append(piece) } else { rows.append([piece]) }
        }
        return rows.flatMap { $0.sorted { $0.across.lowerBound < $1.across.lowerBound } }
    }

    private static func inverted(_ picture: CGImage) -> CGImage {
        let area = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return picture }
        context.draw(picture, in: area)
        context.setBlendMode(.difference)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(area)
        return context.makeImage() ?? picture
    }
}
