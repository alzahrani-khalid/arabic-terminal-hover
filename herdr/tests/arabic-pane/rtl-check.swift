import AppKit
import CoreText
let font = NSFont(name:"Geeza Pro", size:22)!
func offsets(_ input:String, _ indices:[Int]) -> [CGFloat] {
    let text = NSAttributedString(string:"\u{2067}" + input + "\u{2069}",attributes:[.font:font])
    let line = CTLineCreateWithAttributedString(text)
    let positions = indices.map { i in
        // At the bidi boundary after RLI, the secondary caret is the RTL edge.
        var secondary: CGFloat = 0
        let primary=CTLineGetOffsetForStringIndex(line,i+1,&secondary)
        return max(primary,secondary)
    }
    return positions
}
let x = offsets("حُفِظَت",[0,2,4,6])
print("RTL positions of the four base letters",x)
precondition(x[0]>x[1] && x[1]>x[2] && x[2]>x[3])
let n = offsets("١٢ ثانية", [1,3,6])
precondition(n[0]>n[1] && n[1]>n[2])
print("PASS – Geeza Pro Arabic glyph order")
