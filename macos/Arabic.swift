import Foundation
import AppKit

enum Arabic {
    static func attributed(_ phrase: String) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.baseWritingDirection = .rightToLeft
        style.alignment = .right
        style.lineBreakMode = .byWordWrapping
        style.lineSpacing = 3
        return NSAttributedString(string: phrase, attributes: [
            .paragraphStyle: style, .font: NSFont.systemFont(ofSize: 22, weight: .medium),
            .foregroundColor: NSColor.white
        ])
    }

    // NSText accessibility ranges use UTF-16. Match one phrase at a time,
    // including Arabic vowel marks and the numbers on either side of a word.
    static let phrases = try! NSRegularExpression(
        pattern: #"[\p{sc=Arabic}\u064B-\u065F\u0670\d]+(?:[ \t\u00A0\u200C\u200D،٫٬:./%٪–—\-·]*[\p{sc=Arabic}\u064B-\u065F\u0670\d]+)*[؟!؛٪]?"#)
    static let script = try! NSRegularExpression(pattern: #"\p{sc=Arabic}"#)

    static func phrase(in text: String, at index: Int) -> String? {
        let ns = text as NSString
        guard index >= 0, index < ns.length, ns.length <= 512_000 else { return nil }
        let row = ns.lineRange(for: NSRange(location: index, length: 0))
        guard row.length < 8192 else { return nil }
        var result: String?
        phrases.enumerateMatches(in: text, range: row) { match, _, stop in
            guard let range = match?.range, NSLocationInRange(index, range),
                  script.firstMatch(in: text, range: range) != nil else { return }
            result = ns.substring(with: range)
            stop.pointee = true
        }
        return result
    }

    static func utf16Index(column: Int, in line: String) -> Int? {
        var cells = 0, offset = 0
        guard column >= 0 else { return nil }
        for char in line {
            let scalars = char.unicodeScalars
            let wide = scalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F || wcwidth(wchar_t($0.value)) == 2 }
            let width = char == "\t" ? 8 - cells % 8 : (wide ? 2 : 1)
            if cells + width > column { return offset }
            cells += width
            offset += char.utf16.count
        }
        return nil
    }

    static func placement(near mouse: CGPoint, size: CGSize, visible: CGRect) -> CGRect {
        let bounds = visible.insetBy(dx: 8, dy: 8)
        var y = mouse.y - size.height - 22
        if y < bounds.minY { y = mouse.y + 24 }
        return CGRect(x: min(max(mouse.x - size.width / 2, bounds.minX), bounds.maxX - size.width),
                      y: min(max(y, bounds.minY), bounds.maxY - size.height),
                      width: size.width, height: size.height)
    }
}

// The current Rex font is 14x28 backing pixels on Retina. Use the actual
// pane height to accommodate zoom and the remainder between whole rows.
struct TerminalGrid {
    let rows: [String]
    let frame: CGRect
    let height: CGFloat
    let width: CGFloat
    let top: CGFloat
    var valid: Bool {
        !rows.isEmpty && height >= 8 && height <= 64 && frame.width > 0 &&
        abs(height * CGFloat(rows.count) - frame.height) <= height * 1.5
    }

    init(text: String, frame: CGRect) {
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        let nominal = frame.height / CGFloat(max(1, lines.count))
        if lines.last == "", lines.count > 1, nominal.rounded() * CGFloat(lines.count) > frame.height + 3 {
            lines.removeLast()
        }
        self.rows = lines
        self.frame = frame
        let h = frame.height / CGFloat(max(1, lines.count))
        height = abs(h - 14) < 0.34 ? 14 : (h * 2).rounded() / 2
        width = height / 2
        top = frame.minY + max(0, (frame.height - CGFloat(lines.count) * height) / 2)
    }

    func phrase(at point: CGPoint) -> String? {
        guard valid, frame.contains(point) else { return nil }
        let y = Int(floor((point.y - top) / height))
        let x = Int(floor((point.x - frame.minX) / width))
        guard rows.indices.contains(y), let offset = Arabic.utf16Index(column:x, in:rows[y]) else { return nil }
        return Arabic.phrase(in:rows[y], at:offset)
    }

    // An optional one-shot check of the coordinate calculation, using the
    // loaded rows in memory. It never moves the user's pointer.
    func roundTrip() -> Bool {
        guard valid else { return false }
        for (index, row) in rows.enumerated() {
            let ns = row as NSString
            guard let range = Arabic.script.firstMatch(in:row,range:NSRange(location:0,length:ns.length))?.range else { continue }
            let cells = ns.substring(to:range.location).count
            let p = CGPoint(x:frame.minX + (CGFloat(cells)+0.5)*width, y:top + (CGFloat(index)+0.5)*height)
            if phrase(at:p) != nil { return true }
        }
        return false
    }
}
