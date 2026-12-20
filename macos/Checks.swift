import AppKit
import CoreText
@main struct Checks {
    static func checkOverlays() {
        func window(_ owner: Int, _ level: Int, alpha: Double = 1) -> [String: Any] {
            [kCGWindowOwnerPID as String: owner, kCGWindowLayer as String: level,
             kCGWindowAlpha as String: alpha,
             kCGWindowBounds as String: CGRect(x: 0, y: 0, width: 200, height: 100).dictionaryRepresentation]
        }
        let rex = window(42, 0), other = window(43, 0)
        let overlay = window(44, 102), cursor = window(45, Int(CGWindowLevelForKey(.cursorWindow)))
        func accepted(_ windows: [[String: Any]], hit: pid_t?) -> Bool {
            TerminalScope.ownsPoint(CGPoint(x: 30, y: 20), bundleID: "com.superlogical.rex",
                                    pid: 42, windows: windows) { hit }
        }
        precondition(accepted([rex], hit: nil))
        precondition(accepted([window(43, 0, alpha: 0), rex], hit: nil))
        precondition(accepted([cursor, overlay, rex], hit: 42))
        precondition(!accepted([cursor, overlay, rex], hit: 44))
        precondition(!accepted([overlay, rex], hit: nil))
        precondition(!accepted([cursor, overlay, other, rex], hit: 42))
        precondition(!accepted([other, rex], hit: 42))
        precondition(!accepted([overlay], hit: 42))
        precondition(!accepted([], hit: 42))
        print("Passed click-through cursor and overlay checks")
    }

    static func main() {
        checkOverlays()
        for app in ["com.superlogical.rex", "dev.herdr.app", "com.stablyai.orca",
                    "com.apple.Terminal", "dev.warp.Warp-Stable", "com.googlecode.iterm2",
                    "com.mitchellh.ghostty", "com.github.wez.wezterm", "net.kovidgoyal.kitty",
                    "org.alacritty", "com.cmuxterm.app"] {
            guard let scope = TerminalScope.match(app) else { fatalError("Missing terminal") }
            precondition(TerminalScope.allows(app, pid:42, windowOwner:42))
            precondition(!TerminalScope.allows(app, pid:42, windowOwner:43))
            precondition(!TerminalScope.allows(app, pid:42, windowOwner:nil))
            precondition(scope.accepts(role:kAXTextAreaRole, secure:false, labels:["Terminal"], terminalAncestor:false))
            precondition(!scope.accepts(role:kAXTextFieldRole, secure:false, labels:["Terminal"], terminalAncestor:false))
            precondition(!scope.accepts(role:kAXTextAreaRole, secure:true, labels:["Terminal"], terminalAncestor:true))
        }
        for app: String? in [nil, "", "com.apple.finder", "com.apple.Safari", "com.google.Chrome",
                            "com.apple.Notes", "com.apple.systempreferences","com.apple.TextEdit",
                            "com.superlogical.rex.browser","not-a-terminal","com.apple.TerminalHelper"] {
            precondition(TerminalScope.match(app) == nil)
            precondition(!TerminalScope.allows(app, pid:42, windowOwner:42))
        }
        for name in ["Chat", "Search", "Editor", "Browser", "Terminal Settings"] {
            precondition(!TerminalScope.workspace.accepts(role:kAXTextAreaRole, secure:false, labels:[name], terminalAncestor:false))
        }
        precondition(TerminalScope.workspace.accepts(role:kAXStaticTextRole, secure:false, labels:[], terminalAncestor:true))
        precondition(!TerminalScope.workspace.accepts(role:kAXStaticTextRole, secure:false, labels:[], terminalAncestor:false))
        print("Passed terminal app, overlapping window, workspace pane and secure-field checks")
        let samples = [
            ("Tap the yellow متابعة button", "متابعة"),
            ("timer ١٢ ثانية.", "١٢ ثانية"),
            ("Confirm نجرّب ونطابق الرمز on the iPhone", "نجرّب ونطابق الرمز"),
            ("🧲  السرقة والدرع · تجربة للكبار", "السرقة والدرع · تجربة للكبار"),
            ("between البطاقات and خلايا السرعة", "خلايا السرعة"),
            ("Select 12 ثانية.", "12 ثانية"),
            ("Pick 🟡 طابق رموز اللاعبين أولًا and reset", "طابق رموز اللاعبين أولًا"),
            ("Tap: سَلَامٌ عَلَيْكُمْ!", "سَلَامٌ عَلَيْكُمْ!")
        ]
        for (text, expected) in samples {
            let range = (text as NSString).range(of:expected)
            precondition(range.length > 0)
            for i in range.location ..< NSMaxRange(range) {
                let got = Arabic.phrase(in: text, at: i)
                precondition(got == expected, "\(expected) != \(got ?? "nil")")
            }
        }
        precondition(Arabic.phrase(in:"1234 abc",at:1) == nil)
        precondition(Arabic.phrase(in:"abc مرحبا",at:2) == nil)
        precondition(Arabic.phrase(in:"a\n١٢ ثانية\nz",at:4)=="١٢ ثانية")
        precondition(Arabic.phrase(in:"",at:0) == nil)
        precondition(Arabic.utf16Index(column:4, in:"🟡 ١٢") == 4)
        let text = "abc\n🟡 ١٢ ثانية\nxyz"
        let frame = CGRect(x:60,y:30,width:210,height:42)
        precondition(TerminalGrid(text:text,frame:frame).phrase(at:CGPoint(x:89,y:48)) == "١٢ ثانية")
        precondition(TerminalGrid(text:text,frame:frame).phrase(at:CGPoint(x:89,y:36)) == nil)
        precondition(TerminalGrid(text:text,frame:frame).phrase(at:CGPoint(x:89,y:20)) == nil)
        for scale in [1.0,1.5,2.0] {
            let visible = Array(repeating:"", count:52) + ["  السرقة والدرع · ١٢ ثانية"] + Array(repeating:"", count:30)
            let frame = CGRect(x:318,y:50,width:693*scale,height:1162*scale+4)
            for ending in ["", "\n"] {
                let grid = TerminalGrid(text:visible.joined(separator:"\n")+ending,frame:frame)
                precondition(grid.valid && grid.roundTrip())
                precondition(grid.phrase(at:CGPoint(x:318+35*scale,y:52+735*scale)) == "السرقة والدرع · ١٢ ثانية")
                precondition(grid.phrase(at:CGPoint(x:318+35*scale,y:52+749*scale)) == nil)
            }
        }
        for screen in [CGRect(x:-1200,y:300,width:1200,height:800), CGRect(x:0,y:0,width:1440,height:900)] {
            for x in [screen.minX,screen.midX,screen.maxX] {
                for y in [screen.minY,screen.midY,screen.maxY] {
                    let mouse=CGPoint(x:x,y:y)
                    let f=Arabic.placement(near:mouse,size:CGSize(width:250,height:70),visible:screen)
                    precondition(screen.contains(f) && !f.contains(mouse))
                }
            }
        }
        let display = CTLineCreateWithAttributedString(Arabic.attributed("١٢ ثانية"))
        // Numerals read left to right within the right-to-left phrase.
        func x(_ i: Int) -> CGFloat { CTLineGetOffsetForStringIndex(display, i, nil) }
        precondition(x(1) > x(4) && x(4) > x(6))
        let word = CTLineCreateWithAttributedString(Arabic.attributed("البطاقات"))
        precondition(CTLineGetOffsetForStringIndex(word, 1, nil) > CTLineGetOffsetForStringIndex(word, 5, nil))
        print("Passed Core Text right-to-left layout checks")
        print("Passed mixed Arabic, diacritics, digits, emoji, terminal grid, and multi-display placement tests")
    }
}
