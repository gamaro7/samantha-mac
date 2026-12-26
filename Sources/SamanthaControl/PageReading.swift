import AppKit
import SamanthaCore

extension Computer {
    struct Loaded {
        enum Rest { case text(LoadedText), drawing(PictureReading, CGRect, next: Int) }

        let window: AXElement, page: URL?, area: CGRect
        var rest: Rest
        var next: Int { switch rest { case .text(let text): text.next; case .drawing(_, _, let next): next } }
    }

    func read(_ aim: Aim, _ part: Int, _ request: Request) async throws -> String {
        let element = aim.element == window(of: aim.app)?.tab.area ? nil : aim.element
        if let element, element.role == kAXImageRole { return try await readPicture(element, aim, request) }
        if let element, element.role != "AXHeading" { return Reading.window(element, focus: nil, isFull: true).tree.read(0, part: part).text }
        try await waitForPage(in: aim.app)
        let front = window(of: aim.app), page = front?.tab.page
        if element == nil, let loaded, part == loaded.next, loaded.window == front, loaded.page == page { return try await readOn(loaded, in: aim.app, request) }
        let reading = try await Self.read(aim.app, isFull: true).reading, index = element.flatMap(reading.index)
        guard element == nil || index != nil else { throw Problem("It isn't there any more.") }
        func read(leavingOut drawn: CGRect?) -> ScreenTree.Read {
            let pictures = reading.pictures.filter { picture in drawn.map { reading.index(of: picture).map { reading.tree.nodes[$0].frame }?.intersects($0) != true } ?? true }
            return reading.tree.read(index, part: part, isDrawn: drawn != nil) { [numbers = give(pictures)] in numbers[reading.elements[$0]] }
        }
        guard index == nil, let front, let area = reading.tree.nodes.first?.frame, let inside = reading.tree.readArea else { return read(leavingOut: nil).text }
        func left(_ rest: Loaded.Rest) -> Loaded { Loaded(window: front, page: page, area: area, rest: rest) }
        let whole = reading.tree.read(part: part), isLast = part >= whole.parts
        let drawn = whole.isEmpty ? inside : part == 1 || isLast ? await drawn(reading.tree, in: aim.app, area, inside) : nil
        if whole.isPage, isLast, drawn == nil {
            let below = left(.text(LoadedText(reading.tree, after: part == whole.parts ? part : part - 1)))
            guard part == whole.parts else { return try await readOn(below, in: aim.app, request) }
            loaded = below
        }
        let read = read(leavingOut: drawn)
        guard let drawn, part == 1 else { return read.text }
        let picture = try await pass(aim.app, front, area, drawn, request) { $0 }, next = read.parts + 1
        loaded = picture.isWhole ? nil : left(.drawing(picture, drawn, next: next))
        return read.with(picture, next: next)
    }

    private func drawn(_ tree: ScreenTree, in app: App, _ area: CGRect, _ inside: CGRect) async -> CGRect? {
        guard let writing = try? await ScreenCapture.writing(of: app.pid, showing: area, inside: inside) else { return nil }
        return tree.drawn(among: writing)
    }

    private func pass(
        _ app: App, _ window: AXElement, _ area: CGRect, _ page: CGRect, _ request: Request, after earlier: PictureReading = PictureReading(), part: (CGRect) -> CGRect
    ) async throws -> PictureReading {
        try await PictureReading.pass(earlier, height: part(page).height) {
            let now = window.frame ?? area, part = part(page.offsetBy(dx: now.minX - area.minX, dy: now.minY - area.minY))
            return part.isEmpty ? [] : try await ScreenCapture.lines(of: app.pid, showing: now, inside: part)
        } scroll: { try await scroll($0, request) }
    }

    private func scroll(_ distance: Double, _ request: Request) async throws {
        guard case .done = await run([.scroll(control: nil, distance < 0 ? .up : .down, pixels: Int(abs(distance)))], request) else {
            throw Problem("It couldn't be read to the end, because it didn't scroll.")
        }
        try await Task.sleep(for: .milliseconds(300))
    }

    private func readOn(_ last: Loaded, in app: App, _ request: Request) async throws -> String {
        var last = last
        switch last.rest {
        case .text(var text):
            let told = try await text.readOn { try await Self.read(app, isFull: true).reading.tree } scroll: { try await scroll($0, request) }
            last.rest = .text(text)
            loaded = text.isOver ? nil : last
            return told
        case .drawing(let earlier, let drawn, let part):
            let picture = try await pass(app, last.window, last.area, drawn, request, after: earlier) { $0 }
            last.rest = .drawing(picture, drawn, next: part + 1)
            loaded = picture.isWhole ? nil : last
            return picture.told(as: part)
        }
    }

    private func readPicture(_ picture: AXElement, _ aim: Aim, _ request: Request) async throws -> String {
        let reading = try await Self.read(aim.app, isFull: true).reading
        guard let front = window(of: aim.app), let index = reading.index(of: picture), let area = reading.tree.nodes.first?.frame, let inside = reading.tree.readArea else { throw Problem("It isn't there any more.") }
        let start = reading.steady(in: inside), before = reading.tree.text(before: index).map { reading.elements[$0] }
        try await show(before ?? picture, atTheTopOf: inside, isStart: before == nil, request)
        let found = try await pass(aim.app, front, area, inside, request) { picture.frame?.intersection($0) ?? .null }
        if let start { try await bring(start.element, backTo: start.frame.offsetBy(dx: 0, dy: (front.frame ?? area).minY - area.minY), request) }
        return reading.tree.picture(index).with(found)
    }

    private func show(_ element: AXElement, atTheTopOf inside: CGRect, isStart: Bool, _ request: Request) async throws {
        element.perform("AXScrollToVisible")
        try await Task.sleep(for: .milliseconds(300))
        guard let frame = element.frame else { return }
        if isStart { try await scroll(-inside.height * 4, request) } else if frame.maxY - inside.minY > 40 { try await scroll(frame.maxY - inside.minY - 20, request) }
    }

    private func bring(_ element: AXElement, backTo old: CGRect, _ request: Request) async throws {
        element.perform("AXScrollToVisible")
        try await Task.sleep(for: .milliseconds(300))
        guard let now = element.frame, abs(now.minY - old.minY) >= 1 else { return }
        try await scroll(now.minY - old.minY, request)
    }

    private func waitForPage(in app: App) async throws {
        guard app.isBrowser || app.engine != nil, window(of: app)?.subrole == kAXStandardWindowSubrole as String else { return }
        for round in 0..<40 {
            Self.wake(app)
            if let page = window(of: app)?.tab.area, !page.isStillLoading, round > 15 || !page.children.isEmpty { return }
            try await Task.sleep(for: .milliseconds(150))
        }
        throw Problem("The page in \(app.name) can't be read yet. Wait and read again.")
    }
}
