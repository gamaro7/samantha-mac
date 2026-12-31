import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
enum TabBench {
    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        let site = try await TestSite(), only = options.string("only", "")
        defer { site.close() }
        for name in options.string("app", "Google Chrome,Brave Browser,Firefox,Safari").split(separator: ",").map(String.init) {
            do {
                let browser = try await only == "asked" ? TestBrowser(name, inWindowOf: "\(site.address)/start") : TestBrowser(name, isBeside: ["form", "several", "reading"].contains(only))
                do {
                    if ["", "tabs"].contains(only) { try await check(browser, site.address, options.int("count", 3)) }
                    if ["", "hanging"].contains(only) { try await checkHanging(browser, site) }
                    if ["", "link"].contains(only) { try await checkLink(browser, site.address, options.int("count", 3)) }
                    if ["", "form"].contains(only) { try await checkForm(browser, site.address, options.int("count", 3)) }
                    if ["", "several"].contains(only) { try await checkSeveral(browser, site.address) }
                    if ["", "reading"].contains(only) { try await checkReading(browser, site.address, options) }
                    if only == "asked" { try await checkAsked(browser, site.address, options.int("count", 3)) }
                    if ["", "apps"].contains(only) { try await checkApps() }
                    if ["", "back"].contains(only) { try await checkBack(browser, site.address) }
                    if ["", "scrolled"].contains(only) { try await checkScrolled(browser, site.address) }
                    if ["", "zoom"].contains(only) { try await checkZoom(browser, site.address) }
                    if ["", "message"].contains(only) { try await checkMessage(browser, site.address) }
                } catch { report(name, false, "\(error)") }
                try await browser.close()
            } catch { report(name, false, "\(error)") }
        }
    }

    private static func checkMessage(_ browser: TestBrowser, _ site: String) async throws {
        let text = "on my way"
        for (chat, words, sends) in [
            ("Amy", "Reply to Amy: \(text)", true), ("Lena", "Reply to Amy: \(text)", false), ("Amy,Lena", "Reply to Amy: \(text)", false), ("Amy", "Tell Amy \(text)", false),
        ] {
            let computer = Computer(), link = "\(site)/chat/\(chat)", request = UserRequest(words)
            _ = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
            _ = await computer.settle()
            let seen = try await computer.look()
            guard let box = seen.controls.first(where: { $0.label.hasPrefix("Type a message to") }), let send = seen.controls.first(where: { $0.label == "Send" }) else {
                throw BenchError("the chat page shows no box or no button")
            }
            let typing = await computer.perform([.type(control: try await EndToEnd.given(box, by: computer), text: text)], for: request)
            guard case .done = typing else { throw BenchError("typing: \(EndToEnd.describe(typing))") }
            let outcome = await computer.weighedPerform([.press(control: try await EndToEnd.given(send, by: computer), .left)], for: request)
            try await Task.sleep(for: .milliseconds(300))
            let isSent = browser.isShowing("Sent: \(text)"), hasAsked = if case .question = outcome { true } else { false }
            report("\(browser.name), “\(words)” with the chat of \(chat) open", isSent == sends && hasAsked != sends, "\(isSent ? "sent" : "not sent"), \(EndToEnd.describe(outcome))")
        }
    }

    private static func checkReading(_ browser: TestBrowser, _ site: String, _ options: Options) async throws {
        for path in options.string("pages", "report,drawing,moved,feed,window,timeline,editor,mixed").split(separator: ",") {
            try browser.show(URL(string: "\(site)/\(path)")!)
            for _ in 0..<100 where browser.page != "\(site)/\(path)" { try await Task.sleep(for: .milliseconds(50)) }
            guard NSWorkspace.shared.frontmostApplication == browser.app else { throw BenchError("it isn't in front") }
            let moving = path == "moved" ? Task { try await browser.moveWindow(by: 60, after: .seconds(5)) } : nil
            try await PaperBench.check("\(browser.name), \(path)", isDrawn: path != "report", options)
            if let moving {
                try await moving.value
                try await browser.moveWindow(by: -60)
            }
            guard path != "report" else { continue }
            var title: String?, before: String? = ""
            for _ in 0..<8 where title != before || title == nil {
                before = title
                try await Task.sleep(for: .milliseconds(500))
                title = browser.title
            }
            let place = title.map { $0.split(separator: " ").last.flatMap { Int($0) } ?? 0 }
            report("\(browser.name), \(path), back where it was", place.map { $0 < 20 } ?? false, place.map { "\($0) points from the top" } ?? "the page's title can't be read")
        }
    }

    private static func checkAsked(_ browser: TestBrowser, _ site: String, _ count: Int) async throws {
        let computer = Computer(), request = UserRequest("Open two pages in \(browser.name), each in a tab of its own")
        for round in 1...count {
            let first = "\(site)/\(round.isMultiple(of: 2) ? "soon" : "one")/\(round)", second = "\(site)/two/\(round)", tabs = browser.tabs
            var steps: [String] = [], box: Int?
            for step in [Action.open(first), .key(KeyCombo([.cmd], "t")), .type(control: 0, text: second), .key(KeyCombo([], "return"))] {
                guard browser.isInOurs else { throw BenchError("another window is in front") }
                let action: Action = if case .type = step { .type(control: box, text: second) } else { step }
                let outcome = await computer.perform([action], for: request)
                _ = await computer.settle()
                let seen = try await computer.look()
                box = seen.focused
                steps.append("\(action.line.replacing(site, with: "")): \(EndToEnd.describe(outcome)), \(browser.tabs) tabs, \(browser.page?.replacing(site, with: "") ?? "no page")")
            }
            report("\(browser.name), two pages asked for, round \(round)", browser.tabs == tabs + 2 && browser.page == second, steps.joined(separator: "; "))
        }
    }

    private static func checkSeveral(_ browser: TestBrowser, _ site: String) async throws {
        let computer = Computer(), request = UserRequest("Open these pages, each in a tab of its own")
        func act(_ steps: [Action]) async throws -> Snapshot {
            guard NSWorkspace.shared.frontmostApplication == browser.app else { throw BenchError("it isn't in front") }
            for step in steps {
                switch await computer.perform([step], for: request) {
                case .done, .landed, .text: break
                case let other: throw BenchError("\(step.line): \(EndToEnd.describe(other))")
                }
            }
            _ = await computer.settle()
            return try await computer.look()
        }
        func tell(_ what: String, _ isRight: Bool, _ seen: Snapshot) {
            let lines = seen.text.split(separator: "\n").filter { $0.hasPrefix("Tabs") || $0.hasPrefix("Other windows") }.joined(separator: "; ")
            report("\(browser.name), \(what)", isRight, "\(browser.tabs) tabs, \(browser.page ?? "no page"). \(lines.replacing(site, with: ""))")
        }
        func shows(_ seen: Snapshot, _ names: [String]) -> Bool { names.allSatisfy { seen.text.contains("/\($0)") } }
        func link(_ name: String) -> String { "\(site)/\(name)" }
        try browser.show(URL(string: link("lark"))!)
        for _ in 0..<50 where browser.title != "Page /lark" {
            _ = try? await computer.look()
            try await Task.sleep(for: .milliseconds(100))
        }
        let first = browser.tabs
        for (added, name) in ["finch", "wren"].enumerated() {
            var blank = try await act([.key(KeyCombo([.cmd], "t"))])
            for _ in 0..<10 where blank.focused == nil {
                try await Task.sleep(for: .milliseconds(100))
                blank = try await computer.look()
            }
            tell("her new tab key", browser.tabs == first + added + 1, blank)
            guard let box = blank.focused else { throw BenchError("the address bar isn't chosen in the new tab: \(blank.text.prefix(600))") }
            let seen = try await act([.type(control: box, text: link(name)), .key(KeyCombo([], "return"))])
            tell("an address in the new tab", browser.page == link(name) && browser.tabs == first + added + 1 && shows(seen, ["lark", name]) && seen.news(since: blank) == nil, seen)
        }
        let before = try await computer.look(), replaced = try await act([.key(KeyCombo([.cmd], "l")), .type(control: nil, text: link("robin")), .key(KeyCombo([], "return"))])
        tell("a page that takes another's place is told", browser.tabs == first + 2 && replaced.news(since: before)?.contains("Page /wren") == true, replaced)
        guard case .text(let list) = await computer.perform([.find("lark")], for: request), let number = list.firstMatch(of: /#(\d+) tab\b/).flatMap({ Int($0.output.1) }) else { throw BenchError("find gives no tab called lark") }
        let back = try await act([.press(control: number)])
        tell("back to the first tab", browser.page == link("lark") && browser.tabs == first + 2 && back.news(since: replaced) == nil, back)
        var last = back
        for (name, behind) in [("heron", ["lark"]), ("crane", ["lark", "heron"])] {
            _ = try await act([.key(KeyCombo([.cmd], "n"))])
            let seen = try await act([.key(KeyCombo([.cmd], "l")), .type(control: nil, text: link(name)), .key(KeyCombo([], "return"))])
            tell("window \(behind.count + 1)", browser.page == link(name) && behind.allSatisfy { name in seen.otherWindows.contains { $0.contains("Page /\(name)") } } && seen.news(since: last) == nil, seen)
            last = seen
        }
        for _ in 0..<2 { try await browser.press(KeyCombo([.cmd], "w")) }
        guard case .text(let page) = await computer.perform([.read(control: nil)], for: request) else { throw BenchError("the page isn't read") }
        report("\(browser.name), reading the page in front", page.contains("# This is /lark") && page.contains("Part 8 of a page"), page.split(separator: "\n").prefix(3).joined(separator: " / "))
        guard browser.isAlone else { return }
        let open = Action.open(link("finch")), start = try await computer.look(), again = try await act([open])
        let news = again.news(since: start, after: [open]), isTwice = browser.tabs == first + 3
        tell("a page asked for again", browser.page == link("finch") && shows(again, ["lark"]) && (isTwice ? news?.contains("is called \"Page /finch\" too") == true : news == nil && browser.tabs == first + 2), again)
    }

    private static func checkScrolled(_ browser: TestBrowser, _ site: String) async throws {
        try EndToEnd.needScreenRecording()
        try browser.show(URL(string: "\(site)/drawing")!)
        for _ in 0..<100 where browser.page != "\(site)/drawing" { try await Task.sleep(for: .milliseconds(50)) }
        let computer = await EndToEnd.besideHer(), request = UserRequest("Look at this page")
        var looks = Looks(), told: [Int] = []
        let down = Action.scroll(control: nil, .down, pixels: 80), up = Action.scroll(control: nil, .up, pixels: 80)
        for step in [Action.wait(milliseconds: 1_500), .look, down, .look, down, up, up, down] {
            guard browser.isInOurs, case .done = step == .look ? .done : await computer.perform([step], for: request) else { throw BenchError("\(step.line) didn't work") }
            _ = await computer.settle()
            looks.came(to: [], seeing: try await computer.photograph(longEdge: 1_568).outline, after: [step])
            told.append(looks.inVain)
        }
        report("\(browser.name), a page that is a picture, scrolled by 80 points and back", told == [0, 2, 0, 2, 0, 1, 2, 3], "counted in vain: \(told)")
    }

    private static let small = ["Calculator": Calculator.bundle, "Chess": "com.apple.Chess", "Digital Color Meter": "com.apple.DigitalColorMeter"]

    private static func withSmallApps(_ work: () async throws -> Void) async throws {
        func running() -> [NSRunningApplication] { NSWorkspace.shared.runningApplications.filter { small.values.contains($0.bundleIdentifier ?? "") } }
        let old = running()
        defer { for app in running() where !old.contains(app) { app.terminate() } }
        try await work()
    }

    private static func checkApps() async throws {
        let names = small.keys.sorted(), computer = Computer(), request = UserRequest("Open \(names.joined(separator: ", "))")
        try await withSmallApps {
            var seen: [String] = []
            for name in names {
                let outcome = await computer.perform([.open(name)], for: request)
                _ = await computer.settle()
                seen.append("\(name): \(EndToEnd.describe(outcome)), \(try await computer.look().app) in front")
            }
            let isRight = zip(names, seen).allSatisfy { $1 == "\($0): done, \($0) in front" } && NSWorkspace.shared.runningApplications.count { small.values.contains($0.bundleIdentifier ?? "") } == names.count
            report("three apps at once", isRight, seen.joined(separator: "; "))
        }
    }

    private static func checkBack(_ browser: TestBrowser, _ site: String) async throws {
        try await withSmallApps {
            for (name, goesBack, isAnswered, movesOn, end) in [
                ("a job done", true, false, false, "Calculator"), ("a job done after an answer", true, true, false, "Calculator"),
                ("the user went to another app", true, false, true, "Chess"), ("the switch off", false, false, false, browser.name),
            ] {
                var rules = ControlRules()
                rules.goesBack = goesBack
                let computer = Computer(), link = "\(site)/chat/Amy"
                await computer.use(rules)
                var request = UserRequest("Go to \(link) in \(browser.name) and write to Amy")
                func open(_ app: String) async throws {
                    let hands = Computer()
                    guard case .done = await hands.perform([.open(app)], for: UserRequest("Open \(app)")) else { throw BenchError("\(app) didn't open") }
                    _ = await hands.settle()
                }
                func front() -> String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing" }
                try await open("Calculator")
                let opening = await computer.perform([.open(link)], for: request)
                _ = await computer.settle()
                if isAnswered {
                    let task = request.task
                    request = UserRequest("Say on my way")
                    request.isPart(of: task)
                }
                let seen = try await computer.look()
                guard let box = seen.controls.first(where: { $0.label.hasPrefix("Type a message to") }) else { throw BenchError("the chat page shows no box: \(EndToEnd.describe(opening)), \(seen.text.prefix(500))") }
                let typing = await computer.perform([.type(control: try await EndToEnd.given(box, by: computer, for: request), text: "on my way")], for: request), work = front()
                if movesOn { try await open("Chess") }
                await computer.goBack(after: request)
                try await Task.sleep(for: .milliseconds(500))
                report("\(browser.name), \(name)", work == browser.name && front() == end, "\(EndToEnd.describe(typing)) in \(work), then \(front()) in front")
            }
        }
    }

    private static func checkZoom(_ browser: TestBrowser, _ site: String) async throws {
        let computer = Computer(), link = "\(site)/zoom"
        _ = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
        func zoomed() -> Int? { browser.text(with: "Zoomed to ").flatMap { Int($0.dropFirst("Zoomed to ".count)) } }
        for _ in 0..<100 where zoomed() == nil { try await Task.sleep(for: .milliseconds(50)) }
        guard var last = zoomed() else { throw BenchError("the page never said how far it is zoomed") }
        var steps = ["\(last)"], isRight = last == 100
        for (words, holds) in [
            ("Zoom in", { $0 > $1 }), ("Zoom in on this page twice", { $0 > $1 }), ("Zoom out a bit", { $0 < $1 }), ("Reset the zoom", { now, _ in now == 100 }),
            ("Make the page smaller", { $0 < $1 }), ("Zoom to 100%", { now, _ in now == 100 }),
        ] as [(String, (Int, Int) -> Bool)] {
            guard case .act(let actions)? = InstantCommand.parse(words)?.plan(on: try await computer.look()) else { throw BenchError("“\(words)” isn't understood") }
            let outcome = await computer.weighedPerform(actions, for: UserRequest(words))
            guard case .done = outcome else { throw BenchError("“\(words)”: \(EndToEnd.describe(outcome))") }
            for _ in 0..<40 where !holds(zoomed() ?? last, last) { try await Task.sleep(for: .milliseconds(50)) }
            let now = zoomed() ?? 0
            isRight = isRight && holds(now, last)
            steps.append("“\(words)” \(now)")
            last = now
        }
        report("\(browser.name), zoom", isRight, steps.joined(separator: ", ") + " percent")
    }

    private static func checkForm(_ browser: TestBrowser, _ site: String, _ runs: Int) async throws {
        let computer = Computer()
        for (way, answer, what, limit) in [
            ("Return", "soon", "a page that takes 2 seconds", 4_000), ("Go!", "soon", "a page that takes 2 seconds", 4_000),
            ("Return", "late", "a page that takes 6 seconds", 9_000), ("Go!", "late", "a page that takes 6 seconds", 9_000),
            ("Copy the address", "none", "nothing", 4_500), ("Add one", "none", "a new number", 1_500),
        ] {
            for _ in 0..<runs {
                let name = UUID().uuidString.prefix(6), request = UserRequest("Search the library for whales")
                try browser.show(URL(string: "\(site)/form/\(answer)/\(name)")!)
                try await Task.sleep(for: .seconds(2))
                for _ in 0..<60 where browser.page?.hasSuffix("\(name)") != true {
                    try await Task.sleep(for: .milliseconds(200))
                    try await computer.look()
                }
                let seen = try await computer.look()
                guard let box = seen.controls.first(where: { $0.label.hasPrefix("Book title") }) else { throw BenchError("the form isn't found") }
                var actions = [Action.type(control: try await EndToEnd.given(box, by: computer), text: "whales"), .key(KeyCombo([], "return"))]
                if way != "Return" {
                    guard let button = seen.controls.first(where: { $0.label == way }) else { throw BenchError("“\(way)” isn't found") }
                    actions[1] = .press(control: try await EndToEnd.given(button, by: computer), .left)
                }
                let start = ContinuousClock.now, outcome = await computer.weighedPerform(actions, for: request)
                guard case .done = outcome else { throw BenchError("\(way): \(EndToEnd.describe(outcome))") }
                let told = await computer.settle(), took = Int(start.millisecondsToNow)
                let isShown = browser.isShowing("This is /\(answer)/\(name)?q=whales"), isRight = answer == "none" || isShown
                report("\(browser.name), \(way), answered by \(what)", isRight && took < limit, "\(isShown ? "the page shows" : "no new page") after \(took) ms\(told.map { ". She was told: \($0)" } ?? "")")
            }
        }
    }

    private static func checkLink(_ browser: TestBrowser, _ site: String, _ runs: Int) async throws {
        let computer = Computer()
        _ = await computer.perform([.open("\(site)/link/first")], for: UserRequest("Open \(site)/link/first in \(browser.name)"))
        _ = await computer.settle()
        try await computer.look()
        for (kind, what, limit, runs) in [
            ("link", "a page that takes 6 seconds", 9_000, runs), ("count", "nothing but a new number", 4_500, runs), ("download", "a download", 4_500, 1),
        ] {
            for _ in 0..<runs {
                let name = UUID().uuidString.prefix(6), request = UserRequest("Open \(site)/\(kind)/\(name) in \(browser.name) and read the report")
                _ = await computer.perform([.open("\(site)/\(kind)/\(name)")], for: request)
                _ = await computer.settle()
                try await computer.look()
                let search = await computer.perform([.find("read the report")], for: request)
                guard case .text(let found) = search, let number = found.firstMatch(of: /#(\d+)/).flatMap({ Int($0.1) }) else {
                    throw BenchError("the link isn't found: \(EndToEnd.describe(search))")
                }
                let start = ContinuousClock.now, outcome = await computer.weighedPerform([.press(control: number, .left)], for: request)
                guard case .done = outcome else { throw BenchError("the link: \(EndToEnd.describe(outcome))") }
                let told = await computer.settle(), took = Int(start.millisecondsToNow), isRight = kind != "link" || browser.isShowing("This is /late/\(name)")
                report(
                    "\(browser.name), a link to \(what)", isRight && told == nil && took < limit,
                    "she went on after \(took) ms\(isRight ? "" : ", still on the old page")\(told.map { ". She was told: \($0)" } ?? "")")
            }
        }
    }

    private static func checkHanging(_ browser: TestBrowser, _ site: TestSite) async throws {
        let computer = Computer()
        for (kind, what, loads) in [
            ("silent", "a site that doesn't answer once", 2), ("shell", "a page that stays empty once", 2), ("shell#part", "a part of a page that stays empty once", 2), ("script", "a page that hangs on a script once", 2),
            ("late", "a page that takes 6 seconds", 1), ("file", "a download", 1),
        ] where kind != "file" || browser.name != "Safari" {
            let parts = kind.split(separator: "#"), path = "/\(parts[0])/\(UUID().uuidString.prefix(6))"
            let link = site.address + path + (parts.count > 1 ? "#\(parts[1])" : "")
            try await browser.press(KeyCombo([.cmd], "t"))
            let before = browser.tabs, start = ContinuousClock.now
            let outcome = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
            guard case .done = outcome else { throw BenchError("\(what): \(EndToEnd.describe(outcome))") }
            var told = await computer.settle()
            if kind == "silent", told != nil {
                _ = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
                told = await computer.settle()
            }
            let took = Int(start.millisecondsToNow), isShown = told == nil && browser.page == link && browser.isShowing("This is \(path)")
            report(
                "\(browser.name), \(what)", isShown == (kind != "file") && site.loads(of: path) == loads && browser.tabs <= before && took < 30_000,
                "loaded \(site.loads(of: path)) times in \(took) ms, \(before) tabs, then \(browser.tabs)\(told.map { ". She was told: \($0)" } ?? "")")
            if kind == "file" { try await browser.press(KeyCombo([], "esc")) }
        }
    }

    private static func check(_ browser: TestBrowser, _ site: String, _ runs: Int) async throws {
        let computer = Computer()
        func go(_ what: String, _ link: String, addsTab: Bool, _ steps: [Action]? = nil) async throws {
            let before = browser.tabs, start = ContinuousClock.now
            for step in steps ?? [.open(link)] {
                let outcome = await computer.perform([step], for: UserRequest("Go to \(link) in \(browser.name)"))
                guard case .done = outcome else { throw BenchError("\(what): \(EndToEnd.describe(outcome))") }
            }
            while browser.page != link, start.millisecondsToNow < 8_000 {
                try await computer.look()
                try await Task.sleep(for: .milliseconds(30))
            }
            let took = Int(start.millisecondsToNow), after = browser.tabs, page = browser.page
            report("\(browser.name), \(what)", page == link && (after > before) == addsTab, "\(page ?? "no page") in \(took) ms, \(before) tabs, then \(after)")
        }
        let newTab = KeyCombo([.cmd], "t"), typed = [Action.key(KeyCombo([.cmd], "l")), .type(control: nil, text: "\(site)/ab"), .key(KeyCombo([], "return"))]
        try await go("the blank tab it opens with", "\(site)/ab/cd", addsTab: false)
        if browser.isAlone {
            try await browser.press(newTab)
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
            try await Task.sleep(for: .milliseconds(700))
            try await go("a blank tab behind another app", "\(site)/gh", addsTab: false)
            try await go("a page is open", "\(site)/ef", addsTab: true)
        }
        if browser.isAlone, browser.name != "Safari" {
            try await browser.press(newTab)
            _ = await computer.perform([.type(control: nil, text: "best pizza in")], for: UserRequest("type best pizza in"))
            try await go("a half typed search stays", "\(site)/ef", addsTab: true)
        }
        for round in 0..<runs {
            guard try await browser.closeWindow() else {
                print("  \(browser.name), its window was closed: left out, a window stays open")
                break
            }
            let link = "\(site)/round\(round)"
            _ = await computer.perform([.open(browser.name)], for: UserRequest("Open \(browser.name)"))
            _ = await computer.perform([.open(link)], for: UserRequest("Go to \(link) in \(browser.name)"))
            for _ in 0..<100 where browser.page != link { try await Task.sleep(for: .milliseconds(50)) }
            let loose = browser.looseTabs
            report("\(browser.name), its window was closed", browser.page == link && loose <= 1, "\(browser.page ?? "no page"), \(loose) tabs besides the pinned ones")
        }
        for _ in 0..<runs {
            try await browser.press(newTab)
            try await go("a blank tab", "\(site)/ab", addsTab: false)
            try await browser.press(newTab)
            try await go("an address typed in the bar", "\(site)/ab", addsTab: false, typed)
        }
    }
}
