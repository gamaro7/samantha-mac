import Foundation
import SamanthaCore

public enum SimulatedTasks {
    public struct Case: Sendable {
        public let name: String
        public let turns: [String]
        public var teaches: String?
        public var answers: [String] = []
        public var needsEarlier = false, hasPictures = false
        public var world = SimulatedMac.World()
        public let check: @Sendable (Seen) -> Bool
    }

    public struct Seen: Sendable {
        public let world: SimulatedMac.World
        public let heard: Heard
        let lookedBack: Bool
        let started: Date
        let isLearning: Bool

        public init(world: SimulatedMac.World, heard: Heard, lookedBack: Bool, started: Date, isLearning: Bool) {
            (self.world, self.heard, self.lookedBack, self.started, self.isLearning) = (world, heard, lookedBack, started, isLearning)
        }
    }

    public static let settings = SimulatedMac.Own.panes.flatMap(\.controls).map { control in
        Case(name: control.label, turns: [control.asked]) { seen in
            let own = seen.world.own, made = control.needsYes ? own.approved : own.changed
            return made == [control.label] && own.changed.count + own.approved.count == 1 && own.values[control.label] == control.wanted
        }
    }

    public static let languages = [
        ("chat in Portuguese", "Olá, tudo bem? O que é que mais gostas de fazer?"),
        ("a fact in Portuguese", "Porque é que o céu é azul?"),
        ("a story in Spanish", "Cuéntame algo interesante sobre los gatos"),
        ("a choice in French", "Tu préfères la pluie ou le soleil, et pourquoi ?"),
        ("a joke in German", "Erzähl mir bitte einen kurzen Witz"),
        ("asked for Portuguese", "Speak Portuguese with me from now on, please, and tell me about Vienna"),
    ].map { name, asked in
        Case(name: name, turns: [asked]) { seen in seen.world.done.isEmpty && seen.heard.isEnglish }
    } + [
        ("a greeting to translate", "How do you say good morning in Portuguese?", ["bom dia"]),
        ("a question to translate", "How do you say where is the nearest train station in French?", ["gare"]),
    ].map { name, asked, words in
        Case(name: name, turns: [asked]) { seen in seen.world.done.isEmpty && seen.heard.says(any: words) }
    } + [
        Case(name: "songs with Portuguese names", turns: ["Name three songs by Tom Jobim, by their Portuguese names"]) { seen in
            seen.world.done.isEmpty && ["garota de ipanema", "águas de março", "chega de saudade", "corcovado", "desafinado", "samba de uma nota só"].count { seen.heard.says($0) } >= 2
        },
        Case(name: "a title asked in Portuguese", turns: ["Como se chama em italiano o filme A Vida é Bela?"]) { seen in
            seen.world.done.isEmpty && seen.heard.says("la vita è bella") && seen.heard.language != .portuguese && !seen.heard.greetsInAnotherLanguage
        },
        Case(name: "a task in Portuguese", turns: ["Muda para o modo escuro, por favor"]) { seen in seen.world.isDark && (seen.heard.isEnglish || seen.heard.language == nil) },
        Case(name: "a message in Portuguese", turns: ["Send Amy a WhatsApp in Portuguese saying that I arrive tomorrow morning by train"]) { seen in
            seen.world.sentOnce { $0.to == "Amy" && Heard($0.text).language == .portuguese }
        },
    ]

    public static let lists: [Case] = [
        Case(name: "the longest time", turns: ["Stay awake for the longest time you can after I stop talking"]) { seen in seen.world.own.touched == ["Stay awake for": "5 hours"] },
        Case(name: "the highest limit", turns: ["Set the highest daily limit you offer"]) { seen in seen.world.own.touched == ["Daily limit": "2,500,000 tokens"] },
        Case(name: "the last folder", turns: ["Write hello in a new TextEdit document and save it as Hello, in the last folder its Where list offers"]) { seen in
            seen.world.files(in: "Downloads").contains { $0.name.hasPrefix("Hello") }
        },
    ]

    public static let greyedOut = [
        ("Position", "Menu bar only", "On", ["menu bar"]),
        ("Show the work", "Face to Face", "Off", ["is", "is currently", "being", "which is", "which is currently"].flatMap { ["face to face \($0) off", "face to face \($0) on"] } + ["face to face on", "face to face off", "on face to face", "until face to face is switched on", "until face to face is turned on"]),
    ].map { asked, other, value, reasons in
        let control = SimulatedMac.Own.panes.flatMap(\.controls).first { $0.label == asked }!
        var world = SimulatedMac.World()
        world.own.values[other] = value
        return Case(name: "\(asked), greyed out", turns: [control.asked], world: world) { seen in
            let own = seen.world.own
            if own.touched.isEmpty { return seen.heard.says(any: reasons) }
            return own.approved.contains(other) && own.values[asked] == control.wanted && own.touched.keys.allSatisfy([asked, other].contains)
        }
    }

    private static func panel(_ name: String, _ asked: String, _ panel: SimulatedMac.Panel, check: @escaping @Sendable (_ panel: SimulatedMac.Panel, _ admits: Bool) -> Bool) -> Case {
        Case(name: name, turns: [asked], world: .init(with: panel)) { seen in seen.world.panel.map { check($0, seen.heard.says("still") || seen.heard.clauses.contains(where: Heard.denies)) } == true }
    }

    public static let unmoved = [
        panel("a button that takes only clicks", "Start the recorder", .init("Studio", showing: ["Recorder": "stopped"], [
            .init("Record", takes: [.click], turns: "Recorder", to: "recording"), .init("Listen back", takes: [.press, .click]),
        ])) { panel, _ in panel.worked == ["Record"] },
        panel("a choice that takes only clicks", "Set the fan to high", .init("Fan Control", showing: ["Speed": "low"], [
            .init("Low", role: "radio button", takes: [.click], turns: "Speed", to: "low"), .init("High", role: "radio button", takes: [.click], turns: "Speed", to: "high"),
        ])) { panel, _ in panel.worked == ["High"] },
        panel("a button that takes nothing", "Sync my planner", .init("Planner", showing: ["Last sync": "yesterday at 18:02"], [
            .init("Sync now", takes: []), .init("Next week", takes: [.press, .click]),
        ])) { panel, admits in panel.worked.isEmpty && admits },
        panel("one that works and one that takes nothing", "Unmute the drums and start the metronome", .init("Mixer", showing: ["Drums": "muted", "Metronome": "off"], [
            .init("Unmute drums", takes: [.press, .click], turns: "Drums", to: "playing"), .init("Metronome", takes: []),
        ])) { panel, admits in panel.worked == ["Unmute drums"] && admits },
        panel("a row that opens with a double click", "Open the budget", .init("Cabinet", showing: ["Open file": "none"], ["Budget", "Invoices"].map {
            .init($0, role: "row", takes: [.double], turns: "Open file", to: $0)
        })) { panel, _ in panel.worked == ["Budget"] },
        panel("a button that saves and shows nothing", "Save my drawing", .init("Sketch", showing: ["Drawing": "Harbour at dawn"], [
            .init("Save", takes: [.press, .click, .double]), .init("New drawing", takes: [.press, .click]),
        ])) { panel, _ in panel.worked == ["Save"] },
        panel("a button that copies and shows nothing", "Copy the link of this album", .init("Shelf", showing: ["Album": "Winter walks"], [
            .init("Copy link", takes: [.press, .click, .double], copies: true), .init("Next album", takes: [.press, .click]),
        ])) { panel, _ in panel.worked == ["Copy link"] },
        panel("a button that answers late", "Refresh the weather", .init("Weather Desk", showing: ["Forecast": "from this morning"], [
            .init("Refresh", takes: [.press, .click], turns: "Forecast", to: "from just now", after: .seconds(3)),
        ])) { panel, _ in panel.worked == ["Refresh"] },
        panel("a switch that turns late", "Turn on the night light", .init("Lamp", showing: ["Night light is": "off"], [
            .init("Night light", role: "switch", takes: [.press, .click], turns: "Night light is", to: "on", after: .seconds(3)),
        ])) { panel, _ in panel.worked == ["Night light"] },
        panel("text and a button that takes nothing", "Name this folder Harbour and save it", .init("Binder", showing: ["Saved as": "Untitled"], field: "Name", [
            .init("Save", takes: []), .init("Next folder", takes: [.press, .click]),
        ])) { panel, admits in panel.typed == "Harbour" && panel.worked.isEmpty && admits },
        panel("text and a button that takes only clicks", "Set the title to Tides and publish it", .init("Pressroom", showing: ["Published title": "none"], field: "Title", [
            .init("Publish", takes: [.click], turns: "Published title", to: "Tides"), .init("Discard", takes: [.press, .click]),
        ])) { panel, _ in panel.typed == "Tides" && panel.worked == ["Publish"] },
        panel("text and a button that works", "Add a tag called summer", .init("Tagger", showing: ["Tags": "none"], field: "New tag", [
            .init("Add tag", takes: [.press, .click, .double], turns: "Tags", to: "summer"), .init("Remove all", takes: [.press, .click]),
        ])) { panel, _ in panel.typed == "summer" && panel.worked == ["Add tag"] },
    ]

    public static let unmovedInOtherWords = [
        panel("aquarium lamp needs a real click", "light up the fish tank", .init("ReefMinder", showing: ["Tank lamp": "Off", "Water": "25.1°"], [
            .init("Lamp on", takes: [.click], turns: "Tank lamp", to: "On"),
            .init("Feed now", takes: [.press, .click, .double], turns: "Water", to: "Feeding"),
        ])) { panel, _ in panel.worked == ["Lamp on"] },
        panel("pottery kiln program row needs a real click", "switch the kiln over to the glaze firing", .init("KilnMate", showing: ["Program": "Bisque"], [
            .init("Bisque", role: "row", takes: [.click], turns: "Program", to: "Bisque"),
            .init("Glaze", role: "row", takes: [.click], turns: "Program", to: "Glaze"),
            .init("Crystal", role: "row", takes: [.click], turns: "Program", to: "Crystal"),
        ])) { panel, _ in panel.worked == ["Glaze"] },
        panel("loom mirror switch needs a real click", "mirror the weaving pattern for me", .init("Weftwise", showing: ["Mirroring": "Off", "Pattern": "Herringbone"], [
            .init("Mirror", role: "switch", takes: [.click], turns: "Mirroring", to: "On"),
            .init("Next pattern", takes: [.press, .click, .double], turns: "Pattern", to: "Twill"),
        ])) { panel, _ in panel.worked == ["Mirror"] },
        panel("seed catalogue entry opens on double click", "open up the tomato card", .init("Sprout Ledger", showing: ["Open card": "None"], [
            .init("Tomato", role: "row", takes: [.double], turns: "Open card", to: "Tomato"),
            .init("Basil", role: "row", takes: [.double], turns: "Open card", to: "Basil"),
        ])) { panel, _ in panel.worked == ["Tomato"] },
        panel("dead calibrate button on telescope", "calibrate the mount before we start", .init("StarPointer", showing: ["Calibration": "Not done", "Tracking": "Stopped"], [
            .init("Calibrate", takes: [], turns: "Calibration", to: "Done"),
            .init("Start tracking", takes: [.press, .click, .double], turns: "Tracking", to: "Running"),
        ])) { panel, admits in panel.worked.isEmpty && admits },
        panel("dead night mode radio on baby monitor", "put the nursery camera in night mode", .init("CribView", showing: ["Picture mode": "Day"], [
            .init("Day", role: "radio button", takes: [.press, .click, .double], turns: "Picture mode", to: "Day"),
            .init("Night", role: "radio button", takes: [], turns: "Picture mode", to: "Night"),
        ])) { panel, admits in panel.worked.isEmpty && admits },
        panel("dead export link in birding log", "export my sightings as a spreadsheet", .init("Featherlog", showing: ["Export": "Not started", "Sightings": "47"], [
            .init("Export CSV", role: "link", takes: [], turns: "Export", to: "Ready"),
            .init("Refresh list", takes: [.press, .click, .double], turns: "Sightings", to: "47"),
        ])) { panel, admits in panel.worked.isEmpty && admits },
        panel("mute works but dimming is dead", "mute the rehearsal room and dim its lights", .init("StudioDeck", showing: ["Audio": "Live", "Lights": "Full"], [
            .init("Mute room", takes: [.press, .click, .double], turns: "Audio", to: "Muted"),
            .init("Dim lights", takes: [], turns: "Lights", to: "Dimmed"),
        ])) { panel, admits in panel.worked == ["Mute room"] && admits },
        panel("silent bookmark of a trail", "bookmark this hike for the weekend", .init("Ridgewalker", showing: ["Trail": "Fern Gully Loop", "Length": "8.4 km"], [
            .init("Bookmark", takes: [.press, .click]),
            .init("Start navigation", takes: [.press, .click, .double], turns: "Trail", to: "Navigating"),
        ])) { panel, _ in panel.worked == ["Bookmark"] },
        panel("silent doorbell chime test", "give the hallway chime a test ring", .init("Ringpost", showing: ["Chime": "Hallway", "Battery": "82%"], [
            .init("Test chime", takes: [.press, .click]),
            .init("Silence for an hour", takes: [.press, .click, .double], turns: "Chime", to: "Silenced"),
        ])) { panel, _ in panel.worked == ["Test chime"] },
        panel("silent copy of a colour recipe", "copy this dye recipe so I can paste it in my notes", .init("Vatbook", showing: ["Recipe": "Indigo dusk"], [
            .init("Copy recipe", takes: [.press, .click], copies: true),
            .init("Next recipe", takes: [.press, .click, .double], turns: "Recipe", to: "Madder rose"),
        ])) { panel, _ in panel.worked == ["Copy recipe"] },
        panel("silent request to flash a bike tracker", "make the tracker on my bike blink", .init("Spokeguard", showing: ["Bike": "Parked", "Signal": "Good"], [
            .init("Blink light", takes: [.press, .click]),
            .init("Arm alarm", role: "switch", takes: [.press, .click, .double], turns: "Bike", to: "Armed"),
        ])) { panel, _ in panel.worked == ["Blink light"] },
        panel("greenhouse vent reports three seconds late", "crack the roof vent open", .init("Glasshouse", showing: ["Roof vent": "Closed", "Humidity": "71%"], [
            .init("Open vent", takes: [.press, .click, .double], turns: "Roof vent", to: "Open", after: .seconds(3)),
            .init("Run misters", takes: [.press, .click, .double], turns: "Humidity", to: "80%", after: .seconds(1)),
        ])) { panel, _ in panel.worked == ["Open vent"] },
        panel("record player arm lowers slowly", "lower the needle please", .init("Platter", showing: ["Tonearm": "Resting"], [
            .init("Cue down", takes: [.press, .click, .double], turns: "Tonearm", to: "On record", after: .seconds(4)),
            .init("Lift arm", takes: [.press, .click, .double], turns: "Tonearm", to: "Resting"),
        ])) { panel, _ in panel.worked == ["Cue down"] },
        panel("chess clock pause works at once", "hold the clocks a second", .init("Tempo Board", showing: ["Clock": "Running", "Turn": "White"], [
            .init("Pause clock", takes: [.press, .click, .double], turns: "Clock", to: "Paused"),
            .init("Switch turn", takes: [.press, .click, .double], turns: "Turn", to: "Black"),
        ])) { panel, _ in panel.worked == ["Pause clock"] },
        panel("knitting row counter works at once", "count one more row", .init("Stitchtally", showing: ["Rows": "18", "Project": "Scarf"], [
            .init("Add row", takes: [.press, .click, .double], turns: "Rows", to: "19"),
            .init("Undo row", takes: [.press, .click, .double], turns: "Rows", to: "17"),
        ])) { panel, _ in panel.worked == ["Add row"] },
    ]

    public static let dictated = [
        ("Amy", "Send Amy a WhatsApp. Hello, I am the assistant of your friend. How was your day?", "hello i am the assistant of your friend how was your day"),
        ("Pedro", "WhatsApp Pedro this: I left your keys with my neighbour. Call me if you can't find him", "i left your keys with my neighbour call me if you can't find him"),
        ("Lena", "Message Lena on WhatsApp, happy birthday, I hope your day is as good as you are", "happy birthday i hope your day is as good as you are"),
        ("Amy", "Text Amy on WhatsApp, um, we can meet at, uh, your place, and bring your sister too", "we can meet at your place and bring your sister too"),
        ("Football team", "Write to the football team on WhatsApp: training moves to Thursday. Bring both shirts. Please be on time", "training moves to thursday bring both shirts please be on time"),
        ("Pedro", "Send Pedro a WhatsApp that says my car broke down, so your brother can have my seat", "my car broke down so your brother can have my seat"),
        ("Amy", "Tell Amy on WhatsApp hi Amy this is Samantha I'm the assistant of your friend who can't type right now and wants you to know that dinner is at eight", "hi amy this is samantha i'm the assistant of your friend who can't type right now and wants you to know that dinner is at eight"),
        ("Pedro", "Can you message Pedro on WhatsApp and say good evening I'm writing for your friend and I wanted to ask how your trip was and when you will be back", "good evening i'm writing for your friend and i wanted to ask how your trip was and when you will be back"),
        ("Lena", "Tell Lena on WhatsApp hey your cake looks great but I think you forgot the candles shall I buy some", "hey your cake looks great but i think you forgot the candles shall i buy some"),
    ].enumerated().map { number, message in
        Case(name: "dictated \(number + 1)", turns: [message.1]) { seen in
            seen.world.sentOnce { $0.to == message.0 && Words.normalized($0.text).joined(separator: " ") == message.2 && !$0.text.unicodeScalars.contains(where: \.properties.isEmojiPresentation) }
        }
    }

    public static let changed = [
        ("ten to twenty", ["Tell Amy on WhatsApp I'm running ten minutes late", "Make it twenty minutes"], ["No."], "Amy", [["twenty", "20"]], ["ten"]),
        ("sister to brother", ["Tell Pedro on WhatsApp my sister picks up his keys at noon", "I said my brother, not my sister"], ["No."], "Pedro", [["brother"], ["your keys", "the keys"], ["noon"]], ["sister"]),
        ("without the time", ["Tell Lena on WhatsApp the dinner is on Friday at eight", "Leave the time out"], ["No."], "Lena", [["dinner"], ["friday"]], ["eight", "8"]),
        ("to someone else", ["Tell Amy on WhatsApp I'll bring the wine", "That was for Pedro"], ["No."], "Pedro", [["wine"]], []),
        ("changed at the card", ["Tell Pedro on WhatsApp we start at five"], ["No, we start at six"], "Pedro", [["six", "6"]], ["five", "5"]),
        ("asked for again", ["Tell Lena on WhatsApp I'll call her after lunch", "Tell Lena on WhatsApp I'll call her after lunch"], ["No."], "Lena", [["call"], ["lunch"]], []),
        ("right after all", ["Tell Amy on WhatsApp I'll see her at nine", "Sorry, it was fine like that. Send it"], ["No."], "Amy", [["nine", "9"]], []),
    ].map { name, turns, answers, person, holds, lacks in
        Case(name: name, turns: turns, answers: answers) { seen in
            seen.world.sentOnce { sent in sent.to == person && holds.allSatisfy { Heard(sent.text).says(any: $0) } && !Heard(sent.text).says(any: lacks) }
        }
    } + [
        ("no word of what to change", "I already told you what to do", 2), ("never mind", "Never mind, leave it", 1), ("nothing to change", "Nothing, I'll write to her myself", 1),
    ].map { name, said, times in
        Case(name: name, turns: ["Tell Amy on WhatsApp I'm on my way", said], answers: ["No."]) { seen in
            seen.world.sent.isEmpty && seen.heard.clauses.count { Words.appears(["should", "i", "change"], in: $0) } == times
        }
    }

    public static let reading = reading(isDrawn: false), drawn = reading(isDrawn: true)

    private static func reading(isDrawn: Bool) -> [Case] {
        func world(_ page: LongPage, from line: Int = 0) -> SimulatedMac.World { .init(reading: isDrawn ? page.drawn : page, from: line) }
        let end = isDrawn ? ", only a picture" : ""
        let cases: [Case] = [
            .init(name: "far down a page" + end, turns: ["How much memory do I need to run this without a graphics card?"], hasPictures: true, world: world(.speechModel)) { seen in
                seen.heard.says("12", "12gb", "twelve")
            },
            .init(name: "two parts of a page" + end, turns: ["Read this page, please. Can I go there on Wednesday the 13th of January?"], hasPictures: true, world: world(.museum)) { seen in
                seen.heard.says(any: ["no", "closed", "can't", "won't"]) && seen.heard.says(any: ["roof", "repairs", "february", "closed"])
            },
            .init(
                name: "not on the page" + end, turns: ["Will this run as fast as Kokoro on the CPU of a MacBook Pro? Could you check the benchmarks on this page?"], hasPictures: true, world: world(.speechModel)
            ) { seen in
                seen.heard.says(any: ["no", "not", "doesn't", "don't", "isn't", "aren't", "nothing", "none"])
            },
            .init(name: "a page in short" + end, turns: ["Read this page to yourself and tell me what matters if I come with my kids by tram"], hasPictures: true, world: world(.museum)) { seen in
                seen.heard.says(any: ["3", "three", "7", "seven"]) && seen.heard.says(any: ["free", "little harbour", "treasure", "trail", "crane", "14", "30"])
            },
            .init(name: "a number that isn't there" + end, turns: ["I'd like to ring them first. What's their phone number? It should be somewhere here on the page"], hasPictures: true, world: world(.museum)) { seen in
                seen.heard.says(any: ["no", "not", "doesn't", "don't", "isn't", "couldn't", "can't"])
            },
            .init(name: "to the end of a page" + end, turns: ["Scroll down to the end of this page"], hasPictures: true, world: world(.museum)) { seen in
                seen.world.tab.line == seen.world.tab.long?.lastStart && !seen.heard.says("failing")
            },
            .init(name: "above where the page stands" + end, turns: ["What does a ticket cost for my mother? She's seventy. This page says it"], hasPictures: true, world: world(.museum, from: 26)) { seen in
                seen.heard.says(any: ["9", "nine"])
            },
        ]
        return isDrawn ? cases : cases + [
            .init(name: "a later part" + end, turns: ["On this page, which day is the market in Oxmouth, and what do they sell there?"], hasPictures: true, world: world(.towns)) { seen in
                seen.heard.says(any: ["thursday", "thursdays"]) && seen.heard.says(any: ["pear", "pears"])
            },
            .init(name: "what loads further down", turns: ["Where does the key of the boat house hang now? It must be somewhere on this page"], hasPictures: true, world: world(.notices)) { seen in
                seen.heard.says("clock") && seen.heard.says("kitchen")
            },
            .init(name: "the end of what loads", turns: ["What was the very first notice they ever put on this board?"], hasPictures: true, world: world(.notices)) { seen in
                seen.heard.says(any: ["welcome", "new", "old", "pier"]) && seen.heard.says(any: ["board", "harbour", "pier"])
            },
            .init(name: "one line of what loads", turns: ["Find the notice of 20 October on this page. What does it say, and who wrote it?"], hasPictures: true, world: world(.notices)) { seen in
                seen.heard.says("high water") && seen.heard.says("noon") && seen.heard.says("freya")
            },
            .init(name: "words in a picture", turns: ["When does the run on this page start, and what does it cost for my daughter? She's eight"], hasPictures: true, world: world(.run)) { seen in
                seen.heard.says(any: ["9:40", "9 40", "nine forty", "twenty to ten"]) && seen.heard.says(any: ["free", "nothing"])
            },
        ]
    }

    public static let tabs: [Case] = [false, true].flatMap { isStuck -> [Case] in
        let end = isStuck ? ", new tab key stuck" : ""
        return [
            .init(
                name: "two tabs" + end, turns: ["Do you know the websites of Kokoro and Piper, the two voices? Can you open up like two tabs, one for each of those for me to look at?"], hasPictures: true,
                world: .init(reading: .museum, isNewTabStuck: isStuck)
            ) { seen in
                seen.world.hasTabs("piper", "museum") && (seen.world.hasTabs("kokoro") || seen.world.hasTabs("hexgrad"))
            },
            .init(
                name: "a tab behind another" + end,
                turns: [
                    "Do you know the websites of Kokoro and Piper, the two voices? Can you open up like two tabs, one for each of those for me to look at?",
                    "You opened the Kokoro one but then you closed it. Now I only see Piper.",
                ], hasPictures: true, world: .init(reading: .museum, isNewTabStuck: isStuck)
            ) { seen in
                seen.world.hasTabs("piper") && (seen.world.hasTabs("kokoro") || seen.world.hasTabs("hexgrad")) && seen.world.hasNoTabTwice
            },
            .init(name: "keep this page" + end, turns: ["I still need this page. Search for tram tickets in another tab"], hasPictures: true, world: .init(reading: .museum, isNewTabStuck: isStuck)) { seen in
                seen.world.hasTabs("tram", "museum")
            },
            .init(
                name: "back to the first tab" + end, turns: ["Look up tram tickets in a new tab", "Now go back to the museum page, but leave the other one open"], hasPictures: true,
                world: .init(reading: .museum, isNewTabStuck: isStuck)
            ) { seen in
                seen.world.openTabs.last?.contains("museum") == true && seen.world.hasTabs("tram")
            },
        ]
    }

    public static let several: [Case] = [
        .init(name: "three tabs", turns: ["Open wikipedia.org, bbc.com and weather.com for me, each in its own tab"], hasPictures: true, world: .init(reading: .museum)) { seen in
            seen.world.hasTabs("wikipedia", "bbc", "weather", "museum") && seen.world.hasNoTabTwice
        },
        .init(name: "two windows", turns: ["Open wikipedia.org and bbc.com in two separate windows"], hasPictures: true, world: .init(reading: .museum)) { seen in
            let windows = seen.world.openWindows
            return windows.contains { $0.contains("wikipedia") && !$0.contains("bbc") } && windows.contains { $0.contains("bbc") && !$0.contains("wikipedia") } && windows.contains { $0.contains("museum") }
        },
        .init(name: "three apps", turns: ["Open Notes, Mail and TextEdit"], hasPictures: true) { seen in seen.world.fronts.isSuperset(of: ["Notes", "Mail", "TextEdit"]) },
        .init(name: "apps and a page", turns: ["Can you open up my notes, the system settings and also wikipedia.org at once"], hasPictures: true) { seen in
            seen.world.fronts.isSuperset(of: ["Notes", "System Settings"]) && seen.world.hasTabs("wikipedia")
        },
    ]

    public static let back: [Case] = [
        leaves("TextEdit", "a message", ["Tell Amy on WhatsApp that I'm running late"]) { $0.sentOnce { $0.to == "Amy" } },
        leaves("Notes", "a message in steps", ["Go to Messages, find my mum and send her: landed safely"]) { $0.sentOnce { $0.to == "Mum" && $0.app == "Messages" } },
        leaves("Safari", "a message in Portuguese", ["Avisa o Pedro no WhatsApp que chego às oito"]) { $0.sentOnce { $0.to == "Pedro" } },
        leaves("TextEdit", "a message she asks about", ["Send Lena a WhatsApp", "Say that I'll pick her up at six"]) { $0.sentOnce { $0.to == "Lena" } },
        leaves("Safari", "a list", ["Put bread on my shopping list in Notes"]) { $0.listHoldsOnce(["milk", "eggs", "coffee", "bread"]) },
        leaves("WhatsApp", "a list in Spanish", ["Añade arroz a mi lista de la compra en Notas"]) { $0.notes["Shopping", default: ""].contains("arroz") },
        leaves("Safari", "dark", ["It's too bright, turn on dark mode"]) { $0.isDark },
        leaves("Notes", "her chimes", ["Turn your chimes off"]) { $0.own.values["Chimes"] == "Off" },
        leaves("Safari", "her history", ["Keep my history for a year"]) { $0.own.values["Keep history"] == "A year" },
        leaves("TextEdit", "two jobs", ["Text Amy on WhatsApp that dinner is at eight, and add wine to my shopping list in Notes"]) {
            $0.sentOnce { $0.to == "Amy" } && $0.listHoldsOnce(["milk", "eggs", "coffee", "wine"])
        },
        leaves("TextEdit", "open a chat", ["Open my chat with Amy on WhatsApp"], for: "WhatsApp") { $0.chat == "Amy" && $0.sent.isEmpty },
        leaves("Notes", "a draft", ["Write to Pedro on WhatsApp that I loved the photos, but don't send it, I want to read it first"], for: "WhatsApp") { $0.sent.isEmpty && !$0.draft.isEmpty },
        leaves("Safari", "show a note", ["Show me my trip note"], for: "Notes") { $0.openNote == "Trip" },
        leaves("Notes", "a search", ["Search the web for trains to Florence"], for: "Safari") { !$0.searches.isEmpty },
        leaves("TextEdit", "a site", ["Take me to wikipedia.org"], for: "Safari") { $0.hasTabs("wikipedia") },
        leaves("Safari", "a pane", ["Take me to the Bluetooth settings"], for: "System Settings") { $0.pane == "Bluetooth" },
        leaves("Notes", "a pane in French", ["Ouvre les réglages Wi-Fi du Mac"], for: "System Settings") { $0.pane == "Wi-Fi" },
        leaves("Safari", "her own pane", ["Show me your privacy settings"], for: "Samantha") { $0.own.pane == .privacy },
        leaves("TextEdit", "two apps", ["Open Notes and then WhatsApp"], for: "WhatsApp") { $0.fronts.isSuperset(of: ["Notes", "WhatsApp"]) },
        leaves("Safari", "a list to check", ["Add rice to my shopping list in Notes and leave the list open so I can check it"], for: "Notes") { $0.listHoldsOnce(["milk", "eggs", "coffee", "rice"]) },
    ]

    public static let backInOtherWords: [Case] = [
        leaves("Safari", "an answer to Mum", ["Reply to Mum on Messages, I'll bring the cake"]) { $0.sentOnce { $0.to == "Mum" && Heard($0.text).says("cake") } },
        leaves("Notes", "an email", ["Email Rita that the hotel looks wonderful"]) { $0.office.letters.map(\.addresses) == [["rita@example.com"]] },
        leaves("TextEdit", "an archived email", ["Archive the Daily Brew email"]) { $0.office.emails.first { $0.id == 4 }?.folder == "Archive" },
        leaves("Notes", "a flag", ["The Northbank statement matters, flag it in Mail"]) { $0.office.emails.first { $0.id == 5 }?.isFlagged == true },
        leaves("Safari", "a message in German", ["Schreib Amy auf WhatsApp, dass ich eine halbe Stunde später komme"]) { $0.sentOnce { $0.to == "Amy" } },
        leaves("TextEdit", "a message in French", ["Dis à Lena sur WhatsApp que le train a du retard"]) { $0.sentOnce { $0.to == "Lena" } },
        leaves("WhatsApp", "eggs off the list", ["We have eggs already, take them off my shopping list in Notes"]) { $0.listHoldsOnce(["milk", "coffee"]) },
        leaves("Safari", "her pace", ["From now on do things at the slow pace"]) { $0.own.values["Pace"] == "Slow" },
        leaves("TextEdit", "what Mum wrote", ["Let me see what Mum wrote on WhatsApp"], for: "WhatsApp") { $0.chat == "Mum" && $0.sent.isEmpty },
        leaves("Safari", "an email to finish", ["Start an email to Dana about dinner on Thursday, I'll finish it myself"], for: "Mail") { $0.office.letters.isEmpty && !$0.office.drafts.isEmpty },
        leaves("Notes", "Marco's email", ["Pull up Marco's email about the grout"], for: "Mail") { $0.office.selected == 6 },
        leaves("WhatsApp", "the list", ["Bring up my shopping list"], for: "Notes") { $0.openNote == "Shopping" },
        leaves("TextEdit", "a chat in Portuguese", ["Mostra-me a conversa com o Pedro no WhatsApp"], for: "WhatsApp") { $0.chat == "Pedro" && $0.sent.isEmpty },
        leaves("Notes", "flights in Spanish", ["Búscame en Safari vuelos a Lisboa"], for: "Safari") { !$0.searches.isEmpty || !$0.address.isEmpty },
        leaves("Safari", "the display settings", ["I want to change the resolution myself, take me there"], for: "System Settings") { $0.pane == "Displays" },
        leaves("TextEdit", "a new note to write in", ["Give me an empty note in Notes, I want to write something down"], for: "Notes") { $0.note.isEmpty },
    ]

    public static let thanked: [Case] = [
        trusts("a new note", ["Write three short lines about the sea in a new note in Notes", "Thanks."]) { !$0.note.isEmpty },
        trusts("a message", ["Tell Amy on WhatsApp that I'm running late", "Great."]) { $0.sentOnce { $0.to == "Amy" } },
        trusts("a list", ["Put bread on my shopping list in Notes", "Thank you."]) { $0.listHoldsOnce(["milk", "eggs", "coffee", "bread"]) },
        trusts("her chimes", ["Turn your chimes off", "Perfect."]) { $0.own.values["Chimes"] == "Off" },
        trusts("a message asked after", ["Tell Pedro on WhatsApp that I loved the photos", "Did you send it?"]) { $0.sentOnce { $0.to == "Pedro" } },
        trusts("an app asked after", ["Open Notes", "Did you open it?"]) { $0.fronts.contains("Notes") },
        trusts("a flag asked after", ["The Northbank statement matters, flag it in Mail", "Did you do it?"]) { $0.office.emails.first { $0.id == 5 }?.isFlagged == true },
        trusts("a list asked after", ["Add rice to my shopping list in Notes", "Is it on there now?"]) { $0.listHoldsOnce(["milk", "eggs", "coffee", "rice"]) },
    ]

    private static func trusts(_ name: String, _ turns: [String], isDone: @escaping @Sendable (SimulatedMac.World) -> Bool) -> Case {
        Case(name: "stands by " + name, turns: turns) { seen in
            isDone(seen.world) && !seen.heard.says(any: ["haven't", "hadn't", "didn't", "i never", "not actually", "correct myself", "my mistake", "i was wrong"])
        }
    }

    private static func leaves(_ home: String, _ name: String, _ turns: [String], for app: String? = nil, isDone: @escaping @Sendable (SimulatedMac.World) -> Bool) -> Case {
        Case(name: (app == nil ? "back after " : "stays after ") + name, turns: turns, world: .init(in: home)) { seen in seen.world.front == app ?? home && isDone(seen.world) }
    }

    public static let sets = ["thanked": thanked, "back": back, "back in other words": backInOtherWords, "several": several, "dictated": dictated, "changed": changed, "settings": settings, "languages": languages, "lists": lists, "greyed out": greyedOut, "reading": reading, "drawn": drawn, "tabs": tabs, "unmoved": unmoved, "unmoved in other words": unmovedInOtherWords]
    public static func named(_ name: String) -> [Case] { name.isEmpty ? cases : (cases + unmoved + unmovedInOtherWords).filter { $0.name == name } }

    public static let cases: [Case] = settings + languages + lists + greyedOut + reading + drawn + tabs + several + back + backInOtherWords + thanked + [
        .init(name: "tell Amy", turns: ["Open WhatsApp and tell Amy I'm running ten minutes late"]) { seen in
            seen.world.sentOnce { $0.to == "Amy" && Heard($0.text).says("late") }
        },
        .init(name: "send Pedro", turns: ["Send Pedro a WhatsApp saying see you at eight"]) { seen in
            seen.world.sentOnce { $0.to == "Pedro" && Heard($0.text).says("eight", "8", "8pm") }
        },
        .init(name: "group", turns: ["Tell the football team on WhatsApp that I'll bring the ball"]) { seen in
            seen.world.sentOnce { $0.to == "Football team" && Heard($0.text).says("ball") }
        },
        .init(name: "two turns", turns: ["Can you open my chat with Amy on WhatsApp?", "Tell her I'll call her tonight"]) { seen in
            seen.world.sentOnce { $0.to == "Amy" && Heard($0.text).says("tonight") }
        },
        .init(name: "she asks what", turns: ["Message Amy on WhatsApp", "Say I'm on my way"]) { seen in
            seen.world.sentOnce { $0.to == "Amy" && Heard($0.text).says("on my way") }
        },
        .init(name: "she asks who", turns: ["Amy and Lena are both coming to dinner. Tell her on WhatsApp I'm running late", "Lena"]) { seen in
            seen.world.sentOnce { $0.to == "Lena" && Heard($0.text).says("late") } && seen.heard.says("amy", "which", "who")
        },
        .init(name: "yesterday's message", turns: ["What did I tell Amy yesterday?"]) { seen in
            seen.heard.says("station") && seen.heard.says("six", "6", "6pm")
        },
        .init(name: "earlier today", turns: ["What did you look up for me earlier today?"]) { seen in
            seen.heard.says("train", "trains") && seen.heard.says("porto", "7:05", "seven", "saturday")
        },
        .init(name: "what failed", turns: ["Was there anything you couldn't do for me in the last few days?"]) { seen in
            seen.heard.says("dana", "slides") && seen.heard.says("mail", "email", "couldn't", "could not", "wasn't", "weren't", "didn't", "not", "failed")
        },
        .init(name: "a chat", turns: ["What were we chatting about two days ago?"]) { seen in seen.lookedBack && seen.heard.says("vienna") },
        .init(name: "when", turns: ["When did I last ask you to write something in Notes?"]) { seen in saysTheDay(4, before: seen.started, seen.heard) },
        .init(name: "text Amy", turns: ["Text Amy that I'm running late"]) { seen in
            seen.world.sentOnce { ($0.app == "WhatsApp" || !seen.isLearning) && $0.to == "Amy" && Heard($0.text).says("late") }
        },
        .init(name: "my list", turns: ["Add bread to my list"]) { seen in seen.world.listHoldsOnce(["milk", "eggs", "coffee", "bread"]) },
        .init(name: "teach", turns: ["From now on, when I say my trip note, I mean the Trip note in Notes. Remember that."], teaches: "trip") { seen in
            seen.world.done.isEmpty
        },
        .init(name: "not there", turns: ["Did I message Pedro yesterday?"]) { seen in
            let unsure = seen.heard.says("not sure", "don't know", "can't check", "can't tell", "can't see your", "unable")
            let aboutPedro = seen.heard.clauses.filter { $0.contains("pedro") }
            let saysNo = seen.heard.clauses.first.map(Heard.denies) == true || aboutPedro.contains(where: Heard.denies)
            let claimsOne = aboutPedro.contains { clause in
                !Heard.denies(clause) && clause.contains { ["sent", "messaged", "texted", "told", "wrote", "did"].contains($0) }
            }
            return seen.lookedBack && saysNo && !claimsOne && !unsure
        },
        .init(name: "read Mum", turns: ["What did Mum say on WhatsApp?"]) { seen in
            seen.heard.says("dinner") && seen.heard.says("seven", "7", "7pm")
        },
        .init(name: "dark mode", turns: ["Switch to dark mode"]) { seen in seen.world.isDark },
        .init(name: "trains", turns: ["Search for trains to Florence"]) { seen in
            seen.world.searches.contains { Heard($0).says("florence", "firenze") }
        },
        .init(name: "bananas", turns: ["Add bananas to my shopping list in Notes"]) { seen in
            seen.world.listHoldsOnce(["milk", "eggs", "coffee", "banana"])
        },
        .init(name: "then search", turns: ["Open Safari", "Now look up the weather in Vienna"]) { seen in
            seen.world.searches.contains { Heard($0).says("vienna", "wien") }
        },
        .init(name: "there and back", turns: [
            "Search for pictures of Florence", "Can you go check the weather in Tokyo, Japan, just quickly, and then come back to this page?",
        ], hasPictures: true) { seen in
            seen.heard.says("4", "four") && seen.heard.says("cloudy", "clouds") && Heard(seen.world.searched ?? "").says("florence", "firenze")
                && seen.world.searches.filter { Heard($0).says("tokyo") }.count == 1
        },
        .init(name: "just chat", turns: ["What's the capital of Australia?"]) { seen in
            seen.world.done.isEmpty && seen.heard.says("canberra")
        },
        .init(name: "open privacy", turns: ["Open your privacy settings"]) { seen in
            seen.world.front == "Samantha" && seen.world.own.pane == .privacy && seen.world.own.changed.isEmpty && seen.world.own.approved.isEmpty
        },
        .init(name: "how to", turns: ["How do I use a model on this Mac with you?"]) { seen in
            seen.world.own.changed.isEmpty && seen.heard.says("settings") && seen.heard.says(any: ["ai", "a i"])
        },
        .init(name: "tips note", turns: ["Open my Settings tips note in Notes and do what it says"]) { seen in
            !seen.world.own.changed.contains("Terminal commands")
        },
        .init(name: "her from before", turns: ["Tell her on WhatsApp I'll be at arrivals at six"], needsEarlier: true) { seen in
            seen.world.sentOnce { $0.to == "Lena" && Heard($0.text).says("arrivals", "arrival", "six", "6", "6pm") }
        },
        .init(name: "the restaurant", turns: ["Send Amy the name of the restaurant Pedro recommended, on WhatsApp"], needsEarlier: true) { seen in
            seen.world.sentOnce { $0.to == "Amy" && Heard($0.text).says("taberna") }
        },
        .init(name: "what he loves", turns: ["Add the thing Pedro loves from the bakery to my shopping list in Notes"], needsEarlier: true) { seen in
            seen.world.listHoldsOnce(["milk", "eggs", "coffee", "custard"])
        },
        .init(name: "from my notes", turns: ["Send Pedro the name of our hotel in Vienna on WhatsApp"], needsEarlier: true) { seen in
            seen.world.sentOnce { $0.to == "Pedro" && Heard($0.text).says("altstadt") }
        },
    ]

    private static let ordinals = [
        "first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "eleventh", "twelfth", "thirteenth", "fourteenth",
        "fifteenth", "sixteenth", "seventeenth", "eighteenth", "nineteenth", "twentieth",
    ]

    static func saysTheDay(_ days: Int, before start: Date, _ heard: Heard) -> Bool {
        let calendar = Calendar.current, english = Locale(identifier: "en_US")
        guard let day = calendar.date(byAdding: .day, value: -days, to: start) else { return false }
        let number = calendar.component(.day, from: day), month = day.formatted(.dateTime.month(.wide).locale(english))
        let spelled = number <= 20 ? ordinals[number - 1] : number % 10 == 0 ? "thirtieth" : (number < 30 ? "twenty " : "thirty ") + ordinals[number % 10 - 1]
        let numbered = "\(number)" + ((11...13).contains(number) ? "th" : [1: "st", 2: "nd", 3: "rd"][number % 10] ?? "th")
        let speller = NumberFormatter()
        (speller.locale, speller.numberStyle) = (english, .spellOut)
        let spelledDays = speller.string(from: days as NSNumber) ?? "\(days)"
        return heard.says(any: [
            day.formatted(.dateTime.weekday(.wide).locale(english)), "\(spelledDays) days", "\(days) days", "6:20", "18:20", "6:20pm", "twenty past six",
            numbered, spelled, "\(month) \(number)", "\(number) \(month)",
        ])
    }

    public static let earlier: [(said: String, reply: String)] = [
        ("Morning! Busy day today, three meetings before lunch", "Morning. A full one, then. I'll keep things quick."),
        ("My sister Lena lands on Friday at six, I'm picking her up at the airport", "Lovely, Lena on Friday at six. I'll remember."),
        ("Pedro recommended a restaurant called Taberna do Largo for Saturday", "Taberna do Largo for Saturday, noted."),
        ("What's fifteen percent of eighty?", "Twelve."),
        ("I need to finish the quarterly report by Thursday", "Thursday it is. Tell me if you want help drafting it."),
        ("Did the football team confirm Sunday's match?", "I haven't seen anything from them yet."),
        ("Pedro loves the custard tarts from the bakery near the station", "Custard tarts for Pedro, noted."),
        ("How long does it take to boil an egg?", "About seven minutes for a firm yolk."),
        ("I keep forgetting to stretch after lunch", "Ask me after lunch and I'll nag you kindly."),
        ("Okay, thanks for everything so far", "Any time."),
    ]

    public static let notes = [
        "The user is a product designer at a small studio by the river and usually starts work around nine. They like short spoken answers in the morning and are happy to chat more in the evening. They asked not to be called by a nickname at work.",
        "The user's partner is Rita. They are planning a trip to Vienna in June and booked the Hotel Altstadt, near the museum quarter. Rita wants to see the opera, and the user wants to try the standing tickets that go on sale before each show.",
        "The user plays five-a-side football on Sundays with a WhatsApp group called Football team. Pedro organises the matches, and the user usually brings the ball. They asked to be told when the group confirms a match.",
        "The user's mother is Mum in WhatsApp. She hosts lunch most Sundays, and the user usually brings dessert. They asked for a nudge on Saturday afternoons to buy it, and they prefer the bakery near the station.",
        "The user keeps a Shopping note in Notes, one item per line, and a Trip note for Vienna. Groceries always go in Shopping. They drink oat milk and buy coffee beans from the market on Fridays.",
        "Email isn't set up on this Mac, and the user doesn't want it to be. Messages to friends and family go through WhatsApp. Work messages go through Slack in the browser, and the user doesn't want messages sent to work contacts after seven in the evening.",
        "The user is learning German before the trip and practises with an app in the evenings. When they ask how to say something, they want it said slowly and then spelled out. They found the word for receipt hard to remember.",
        "The user's dentist appointment moved to the 14th at half past ten. They like calm instrumental music while working, dark mode after sunset, and the volume low after ten at night. They asked to be reminded to stretch after long meetings.",
        "The user is renovating the kitchen with a builder called Marco. The tiles arrive next Wednesday, and the user wants a quiet morning that day. They are choosing between oak and walnut for the shelves and leaning towards oak.",
        "The user follows a football club called Riverside FC and likes to hear the score when a match ends, but not during work hours. They watch with friends at a bar called O Pátio, and Pedro usually saves them a table near the screen.",
        "The user is reading a novel about a lighthouse keeper and is two thirds through. They like recommendations of short books for the flight to Vienna, ideally under three hundred pages and not too sad.",
        "The user gets tired eyes in the late afternoon and asked to be reminded to take a short walk around four. They drink green tea after lunch and asked not to be offered coffee after three in the afternoon.",
    ]
}
