import CoreGraphics
import Foundation
import SamanthaCore

public struct LongPage: Sendable {
    let title: String, address: String, lines: [String]
    private(set) var tree: ScreenTree, isDrawn = false

    static let linesOnScreen = 9
    static let lineHeight = 52
    static let firstNode = 2

    private init(_ title: String, at address: String, _ text: String) {
        (self.title, self.address) = (title, address)
        var tree = ScreenTree(), lines: [String] = []
        let area = CGRect(x: 0, y: 0, width: 1_000, height: 600)
        let page = tree.add(.init("AXWebArea", title: title, frame: area), to: tree.add(.init("AXWindow", title: title, frame: area)))
        for (place, written) in text.components(separatedBy: "\n").enumerated() {
            let level = written.prefix { $0 == "#" }.count, line = level == 0 ? written : String(written.dropFirst(level + 1))
            let frame = CGRect(x: 10, y: place * Self.lineHeight, width: 900, height: 40)
            tree.add(level == 0 ? .init("AXStaticText", value: line, frame: frame) : .init("AXHeading", title: line, frame: frame, level: level), to: page)
            lines.append(line)
        }
        (self.tree, self.lines) = (tree, lines)
    }

    init?(site address: String) {
        guard !address.contains(where: \.isWhitespace), let parts = URLComponents(string: address.contains("://") ? address : "https://\(address)"), parts.query == nil,
            let host = parts.host, host.contains(".") else { return nil }
        let name = (parts.path.split(separator: "/").last.map { "\($0) - " } ?? "") + host
        self.init(name, at: address, "# \(name)\nWelcome. You are on the page \(address).\n## News\nNothing new this week.")
    }

    var drawn: LongPage {
        var page = self
        (page.isDrawn, page.tree) = (true, ScreenTree())
        let area = tree.nodes[0].frame, top = page.tree.add(.init("AXWebArea", title: title, frame: area), to: page.tree.add(.init("AXWindow", title: title, frame: area)))
        page.tree.add(.init("AXImage", frame: area), to: top)
        return page
    }

    var lastStart: Int { max(0, lines.count - Self.linesOnScreen) }

    static let speechModel = LongPage(
        "lark-voices/lark: Open text to speech", at: "code.example.com/lark-voices/lark",
        """
        # Lark
        Open text to speech with a voice you can direct
        Lark is a family of three open speech models. It reads text aloud in 23 languages.
        You can ask for a calm, happy or worried voice, and copy a voice from ten seconds of sound.
        ## News
        12 November: Lark Turbo is out, with one step instead of ten in the decoder.
        3 September: Lark Multilingual adds Greek, Finnish and Swahili.
        28 May: the first release, for English only.
        ## Choose a model
        Lark Turbo, 350 million parameters. For voice agents. English only.
        Lark Multilingual, 500 million parameters. For apps in many languages.
        Lark Original, 500 million parameters. For films and games, with the most control.
        ## Install it
        You need Python 3.11. Other versions are not tested.
        pip install lark-voices
        Or get the code and install it from the folder:
        git clone code.example.com/lark-voices/lark
        cd lark
        pip install -e .
        We built and tested it on Debian 12. The versions of its parts are fixed in pyproject.toml.
        ## Use it
        from lark import LarkTurbo
        model = LarkTurbo.load(device="cuda")
        sound = model.say("The ferry leaves at noon.", voice="harbour.wav")
        sound.save("ferry.wav")
        See example_mac.py for a Mac and example_languages.py for other languages.
        ## Direct the voice
        Keep feeling at 0.5 and guidance at 0.5 for most texts.
        If the voice you copy speaks fast, lower guidance to about 0.3.
        For dramatic lines, raise feeling to 0.7 and lower guidance.
        More feeling makes the speech faster. Less guidance slows it down again.
        ## Sounds in the text
        Write [laugh], [cough] or [sigh] and Turbo makes the sound in the same voice.
        The other two models read these words aloud, so leave them out there.
        ## Languages
        Arabic, Danish, Dutch, English, Finnish, French, German, Greek, Hebrew, Hindi, Italian,
        Japanese, Korean, Malay, Norwegian, Polish, Portuguese, Russian, Spanish, Swahili,
        Swedish, Turkish and Chinese.
        ## Listening tests
        In a blind test with 400 people, 63 of 100 chose Lark Turbo over a paid service.
        The other tests are on the demo page, with every sample.
        ## What it needs
        A graphics card with 8 GB for the 500 million models, or 5 GB for Turbo.
        Without a graphics card it runs on the processor, and then it needs 12 GB of memory.
        ## Every sound is marked
        Each file holds a watermark that people can't hear. It survives MP3 and most editing.
        To look for it, use find_mark.py.
        ## Limits
        Texts over 40 seconds drift. Split them at the end of a sentence.
        Numbers and dates are read better when you write them as words.
        A copied voice keeps the accent of its sample, also in another language.
        ## Common questions
        Can I sell what I make with it? Yes, the licence is MIT.
        Can I train it on my own voice? Not yet. We plan to share the training code in spring.
        Why does the first sentence take longer? The model gets ready on first use.
        ## Thanks
        To the people behind the tokenizer, the vocoder and the data we built on.
        ## Cite us
        Lark Voices, Lark: open text to speech, 2026.
        Please don't use this model for anything bad.
        """)

    static let museum = LongPage(
        "Visit us - Harbour Museum", at: "harbourmuseum.example.org/visit",
        """
        # Plan your visit
        The Harbour Museum tells the story of the port, its ships and the people who built them.
        ## Opening hours
        April to October: every day from 10 to 18.
        November to March: every day from 11 to 16.
        The last entry is one hour before we close.
        ## Tickets
        Adults 14 euros. Students and people over 65, 9 euros. Children under 12 come in free.
        A family ticket for two adults and up to three children costs 30 euros.
        Buy them online or at the desk. Online tickets are for a set half hour.
        ## Getting here
        Tram 3 and 7 stop at Old Quay, two minutes from the door.
        By train, get out at Central and walk along the water for 15 minutes.
        There is no car park. The nearest one is under the fish market.
        Bicycles can stand in the yard behind the crane.
        ## What to see
        The Rope Hall: how a rope of 200 metres was made by hand.
        The Wreck: a merchant ship from 1642, raised from the harbour floor in 1987.
        The Engine Room: three steam engines, one of them running at 14:00.
        The Map Room: charts from five centuries, and a table to draw your own.
        ## With children
        The Little Harbour is for children from 3 to 8. They load a ship and work a crane.
        A treasure trail starts at the desk. It takes about an hour.
        Prams can go everywhere except the lower deck of the Wreck.
        ## Eating and drinking
        The café on the first floor serves soup, bread and cake until half an hour before we close.
        You can eat your own food at the tables in the yard.
        ## Accessibility
        Every floor has a lift. Wheelchairs are free to borrow at the desk.
        The tour with sign language is on the first Saturday of the month at 13:00.
        Guide dogs are welcome.
        ## Groups and schools
        Groups of ten or more pay 11 euros each. Please book a week ahead.
        Schools come in free, with a guide for each class.
        ## Photos and bags
        You can take photos without a flash. Large bags go in the lockers, for one euro.
        ## Before you come in winter
        From 7 January to 2 February the museum is closed for repairs to the roof.
        On Mondays in winter only the Rope Hall and the café are open.
        On 24, 25 and 31 December we are closed.
        ## The shop
        Books, model ships and rope bracelets made in the hall.
        ## Our newsletter
        Once a month, with new exhibitions and evening talks.
        ## Contact
        Ring us between 9 and 16, or write to the desk.
        Lost something? We keep it for three months.
        """)

    static let towns = LongPage(
        "Market towns of the Ember valley", at: "embervalley.example.org/markets",
        "# Market towns of the Ember valley\n" + names.enumerated().map { place, name in
            let day = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][place % 6], goods = ["wool", "honey", "baskets", "pears", "cheese", "boots", "candles"][place % 7]
            return """
                ## \(name)
                \(name) stands on the \(place.isMultiple(of: 2) ? "north" : "south") bank of the Ember and has had a right to hold a market since the year \(1_210 + place * 7).
                The market is on \(day), from eight in the morning until the church bell rings at two. Most stalls sell \(goods), and a few sell bread and plants.
                Park by the old mill and walk over the bridge. The bus from the valley station stops at the well every \(20 + place) minutes, and dogs are welcome on a lead.
                The oldest house in \(name) is the inn, where the traders used to sleep the night before. Today it has \(4 + place % 9) rooms and a small museum about the market in its cellar.
                """
        }.joined(separator: "\n"))

    private static let names = [
        "Aldbrook", "Barrowby", "Cawden", "Dunmere", "Eastley", "Farrowdale", "Greywick", "Hollin", "Ivelow", "Jarrold", "Kelder", "Lowick", "Marbeck", "Netherby", "Oakhanger", "Pellow",
        "Quenby", "Ravensty", "Selwick", "Thornham", "Ulverby", "Vennel", "Wexcombe", "Yarrow", "Zeal", "Ashgill", "Brindle", "Coldbeck", "Drayford", "Elmstow", "Fenwath", "Gillbeck", "Harthope",
        "Inglewath", "Juniper Hill", "Kirkden", "Langmoor", "Millom", "Norbeck", "Orrest", "Penhow", "Quarnford", "Rushmere", "Staveley", "Tarnside", "Oxmouth", "Wansford", "Yewdale",
    ]
}
