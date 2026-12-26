import AppKit

enum TestPaper {
    static let drawn = (1...60).map { "Sheet line \($0): the \(ships[$0 % ships.count]) left berth \($0 % 9 + 1) at \($0 % 12 + 6):\($0 % 6)5" }
    private static let ships = ["Lark", "Heron", "Curlew", "Plover", "Gannet"]
    private static let cranes = (1...60).map { "Crane \($0) was checked in week \($0 % 52 + 1) and lifts \($0 * 3) tons." }
    private static let berths = (1...50).map { ["Berth \($0)", "\($0 * 4) m", "\($0 % 9 + 4) m"] }
    private static let log = (1...200).map { "Entry \($0): wind from the north." }.joined(separator: " ") + " The log ends here."

    static let expected = [
        "# Harbour report", "## Cranes", cranes[0], cranes[59], "## Rules", "1. Wear a helmet", "3. Call the tower", "- Ropes", "- Chains", "## Berths", "Berth | Length | Depth",
        berths[0].joined(separator: " | "), berths[49].joined(separator: " | "), "Ship name", "The log ends here.", "## Last words", "The harbour closes at noon on Friday.",
    ]
    static let unexpected = ["Hidden note"]

    static var report: String {
        """
        <!doctype html><title>Harbour report</title><nav><a href=/a>Home</a> <a href=/b>Ships</a> <a href=/c>Contact</a></nav>
        <main><h1>Harbour report</h1><p>All that was checked this year.</p><h2>Cranes</h2>\(cranes.map { "<p>\($0)</p>" }.joined())
        <h2>Rules</h2><ol><li>Wear a helmet<li>Keep off the rails<li>Call the tower</ol><ul><li>Ropes<li>Chains</ul><p style='display:none'>Hidden note</p>
        <h2>Berths</h2><table><tr><th>Berth<th>Length<th>Depth</tr>\(berths.map { "<tr>" + $0.map { "<td>\($0)" }.joined() + "</tr>" }.joined())</table>
        <label>Ship name <input value=Lark></label><p><textarea aria-label=Log rows=4 cols=60>\(log)</textarea></p>
        <h2>Last words</h2><p>The harbour closes at noon on Friday.</p></main><footer>Printed in Porto</footer>
        """
    }

    static var drawing: String {
        """
        <!doctype html><title>Drawing 0</title><body style='margin:0'><canvas id=c style='width:900px;height:2700px'></canvas><script>
        c.width=1800;c.height=5400;const pen=c.getContext('2d');pen.scale(2,2);pen.fillStyle='white';pen.fillRect(0,0,900,2700);pen.fillStyle='black';pen.font='20px Helvetica';
        \(drawn.debugDescription).forEach((line,at)=>pen.fillText(line,40,50+at*44));onscroll=()=>document.title='Drawing '+Math.round(scrollY)
        </script>
        """
    }

    static func pdf(to file: URL, isScanned: Bool) throws {
        var page = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let context = CGContext(file as CFURL, mediaBox: &page, nil) else { throw BenchError("no test scan") }
        for start in stride(from: 0, to: drawn.count, by: 20) {
            let sheet = NSImage(size: page.size, flipped: true) { area in
                NSColor.white.setFill()
                area.fill()
                for (row, line) in drawn[start..<start + 20].enumerated() { line.draw(at: CGPoint(x: 50, y: 50 + row * 38), withAttributes: [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.black]) }
                return true
            }
            context.beginPDFPage(nil)
            defer { context.endPDFPage() }
            guard isScanned else {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                sheet.draw(in: page)
                NSGraphicsContext.restoreGraphicsState()
                continue
            }
            guard let picture = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 1_785, pixelsHigh: 2_526, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                let pen = NSGraphicsContext(bitmapImageRep: picture)
            else { throw BenchError("no test scan") }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = pen
            sheet.draw(in: CGRect(x: 0, y: 0, width: 1_785, height: 2_526))
            NSGraphicsContext.restoreGraphicsState()
            context.draw(picture.cgImage!, in: page)
        }
        context.closePDF()
    }
}
