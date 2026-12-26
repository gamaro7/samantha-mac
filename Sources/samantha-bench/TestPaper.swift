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
        <!doctype html><title>Drawing</title><body style='margin:0'><canvas id=c style='width:900px;height:2700px'></canvas><script>
        \(pen("c", drawn))\(placed)
        </script>
        """
    }

    private static let rows = "const lines=\(drawn.debugDescription),tall=70,row=(line,at)=>`<p style='position:absolute;top:${at*tall}px;margin:0;height:${tall}px;font:20px Helvetica'>${line}</p>`"

    private static let placed = "const called=document.title;addEventListener('scroll',seen=>document.title=called+' '+Math.round(seen.target.scrollTop??scrollY),true)"

    static var feed: String {
        """
        <!doctype html><title>Feed</title><main id=all></main><p id=more>Loading more</p><script>
        \(rows);let shown=0,isBusy=false
        const add=()=>{for(const line of lines.slice(shown,shown+12))all.insertAdjacentHTML('beforeend',`<article style='height:70px;font:20px Helvetica'>${line}</article>`);shown+=12;more.hidden=shown>=lines.length}
        const fill=()=>{if(isBusy||more.hidden||innerHeight+scrollY<=document.body.scrollHeight-200)return;isBusy=true;setTimeout(()=>{add();isBusy=false;fill()},700)}
        \(placed);add();fill();onscroll=fill;onresize=fill
        </script>
        """
    }

    static var window: String {
        """
        <!doctype html><title>Timeline</title><body style='margin:0'><main id=all style='position:relative'></main><script>
        \(rows);all.style.height=lines.length*tall+'px'
        const show=()=>{const first=Math.max(0,Math.floor(scrollY/tall)-3);all.innerHTML=lines.slice(first,Math.ceil((scrollY+innerHeight)/tall)+3).map((line,at)=>row(line,first+at)).join('')}
        \(placed);onscroll=show;onresize=show;show()
        </script>
        """
    }

    static var timeline: String {
        """
        <!doctype html><title>Stream</title><style>body{margin:0;padding-top:60px;font:20px Helvetica}header{position:fixed;top:0;left:0;right:0;height:60px;background:#eee}article{position:absolute;height:110px}p{margin:0}</style>
        <header>Harbour stream <button>Home</button> <button>Search</button></header><main id=all style='position:relative'></main><script>
        \(rows);const high=110;let ready=20,isBusy=false,late
        const show=()=>{const first=Math.max(0,Math.floor(scrollY/high)-16),end=Math.min(ready,Math.ceil((scrollY+innerHeight)/high)+16)
        all.style.height=ready*high+'px';all.innerHTML=lines.slice(first,end).map((line,at)=>`<article style='top:${(first+at)*high}px'><p>${line}</p><button>Reply</button> <button>Like</button></article>`).join('')
        if(!isBusy&&ready<lines.length&&innerHeight+scrollY>all.offsetHeight-400){isBusy=true;setTimeout(()=>{ready+=20;isBusy=false;show()},900)}}
        \(placed);onscroll=onresize=()=>{clearTimeout(late);late=setTimeout(show,150)};show()
        </script>
        """
    }

    static var editor: String {
        """
        <!doctype html><title>Editor</title><body style='margin:0;height:100vh;display:flex;flex-direction:column'>
        <header style='padding:8px'><b>Harbour sheet</b> \(["File", "Edit", "View", "Insert", "Format", "Tools", "Help"].map { "<button>\($0)</button>" }.joined()) <span>Saved to your drive</span></header>
        <div style='flex:1;overflow:auto;background:#eee'><canvas id=c style='display:block;margin:20px auto;width:900px;height:2700px'></canvas></div><script>
        \(pen("c", drawn))\(placed)</script>
        """
    }

    static var mixed: String {
        """
        <!doctype html><title>Mixed</title><style>p{height:26px;margin:0;font:20px Helvetica}</style><main>\(drawn[..<20].map { "<p>\($0)</p>" }.joined())
        <img id=i width=900 height=900>\(drawn[40...].map { "<p>\($0)</p>" }.joined())</main><canvas id=c hidden></canvas><script>
        \(pen("c", Array(drawn[20..<40]), tall: 900));i.src=c.toDataURL();\(placed)</script>
        """
    }

    private static func pen(_ id: String, _ lines: [String], tall: Int = 2_700) -> String {
        """
        \(id).width=1800;\(id).height=\(tall * 2);const pen=\(id).getContext('2d');pen.scale(2,2);pen.fillStyle='white';pen.fillRect(0,0,900,\(tall));pen.fillStyle='black';pen.font='20px Helvetica';
        \(lines.debugDescription).forEach((line,at)=>pen.fillText(line,40,50+at*44));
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
