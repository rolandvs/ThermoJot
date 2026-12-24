import UIKit

enum TextSize: Int, CaseIterable {
    case normal, tall, big

    var label: String {
        switch self {
        case .normal: String(localized: "Normal")
        case .tall: String(localized: "Tall")
        case .big: String(localized: "Large")
        }
    }
    /// Tekens per regel op 58 mm papier (384 punten breed).
    var columns: Int { self == .big ? 16 : 32 }
    /// Waarde voor GS ! n
    var escByte: UInt8 {
        switch self { case .normal: 0x00; case .tall: 0x01; case .big: 0x11 }
    }
    /// Lettergrootte in punten voor de afbeeldingsmodus.
    var imageFontSize: CGFloat {
        switch self { case .normal: 24; case .tall: 34; case .big: 44 }
    }
}

enum Align: Int, CaseIterable {
    case left, center, right

    var symbol: String {
        switch self { case .left: "text.alignleft"; case .center: "text.aligncenter"; case .right: "text.alignright" }
    }
    var nsAlign: NSTextAlignment {
        switch self { case .left: .left; case .center: .center; case .right: .right }
    }
}

struct PrintOptions {
    var size: TextSize
    var align: Align
    var bold: Bool
}

/// Bouwt ESC/POS-opdrachten voor een 58 mm-bonprinter.
enum ESCPOS {
    static let feed = Data([0x1B, 0x64, 0x03])

    /// Breekt tekst af op hele woorden; te lange woorden worden geknipt.
    static func wrap(_ text: String, width: Int) -> [String] {
        var out: [String] = []
        let clean = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\t", with: "    ")
        for para in clean.split(separator: "\n", omittingEmptySubsequences: false) {
            if para.trimmingCharacters(in: .whitespaces).isEmpty {
                out.append("")
                continue
            }
            var line = ""
            for var word in para.split(separator: " ").map(String.init) {
                while word.count > width {
                    if !line.isEmpty { out.append(line); line = "" }
                    out.append(String(word.prefix(width)))
                    word = String(word.dropFirst(width))
                }
                if line.isEmpty {
                    line = word
                } else if line.count + 1 + word.count <= width {
                    line += " " + word
                } else {
                    out.append(line)
                    line = word
                }
            }
            out.append(line)
        }
        return out
    }

    /// Zet tekst om naar Windows-1252 (€, é, ë, ï …). Onbekende tekens worden '?'.
    static func encode(_ s: String) -> [UInt8] {
        var bytes: [UInt8] = []
        for ch in s {
            if let d = String(ch).data(using: .windowsCP1252), d.count == 1 {
                bytes.append(d[d.startIndex])
            } else {
                bytes.append(0x3F)
            }
        }
        return bytes
    }

    /// Snelle tekstmodus: de printer gebruikt zijn eigen lettertype.
    static func textJob(_ text: String, _ o: PrintOptions) -> Data {
        var b: [UInt8] = [
            0x1B, 0x40,                    // reset
            0x1B, 0x74, 16,                // tekentabel WPC1252
            0x1B, 0x61, UInt8(o.align.rawValue),
            0x1D, 0x21, o.size.escByte,
            0x1B, 0x45, o.bold ? 1 : 0,
        ]
        for line in wrap(text, width: o.size.columns) {
            b += encode(line)
            b.append(0x0A)
        }
        b += [0x1D, 0x21, 0x00, 0x1B, 0x45, 0x00, 0x1B, 0x61, 0x00, 0x1B, 0x64, 0x04]
        return Data(b)
    }

    /// Tekent de tekst als afbeelding van 384 punten breed (werkt ook met emoji).
    static func renderImage(_ text: String, _ o: PrintOptions) -> UIImage {
        let width: CGFloat = 384
        let pad: CGFloat = 4
        let para = NSMutableParagraphStyle()
        para.alignment = o.align.nsAlign
        para.lineBreakMode = .byWordWrapping
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: o.size.imageFontSize, weight: o.bold ? .semibold : .regular),
            .foregroundColor: UIColor.black,
            .paragraphStyle: para,
        ]
        let str = NSAttributedString(string: text.isEmpty ? " " : text, attributes: attrs)
        let box = str.boundingRect(
            with: CGSize(width: width - 2 * pad, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        let height = ceil(box.height) + 8

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            str.draw(with: CGRect(x: pad, y: 4, width: width - 2 * pad, height: height),
                     options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
    }

    static func imageJob(_ text: String, _ o: PrintOptions) -> Data {
        guard let cg = renderImage(text, o).cgImage else { return Data() }
        let w = cg.width, h = cg.height
        var gray = [UInt8](repeating: 255, count: w * h)
        gray.withUnsafeMutableBytes { buf in
            if let ctx = CGContext(data: buf.baseAddress, width: w, height: h,
                                   bitsPerComponent: 8, bytesPerRow: w,
                                   space: CGColorSpaceCreateDeviceGray(),
                                   bitmapInfo: CGImageAlphaInfo.none.rawValue) {
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
        }

        let bpr = (w + 7) / 8
        var b: [UInt8] = [0x1B, 0x40]
        var y0 = 0
        while y0 < h {
            let band = min(48, h - y0)  // in stroken, zodat de printer bijhoudt
            b += [0x1D, 0x76, 0x30, 0x00,
                  UInt8(bpr & 0xFF), UInt8(bpr >> 8),
                  UInt8(band & 0xFF), UInt8(band >> 8)]
            for y in y0..<(y0 + band) {
                for bx in 0..<bpr {
                    var v: UInt8 = 0
                    for k in 0..<8 {
                        let x = bx * 8 + k
                        if x < w && gray[y * w + x] < 140 { v |= 0x80 >> UInt8(k) }
                    }
                    b.append(v)
                }
            }
            y0 += band
        }
        b += [0x1B, 0x64, 0x04]
        return Data(b)
    }
}
