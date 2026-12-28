import Foundation

// Port of Android's `chat/ChatText.kt`: message limits, links, emoji-only messages and the emoji
// picker's catalogue.

/// The API's limit on a message, counted after trimming, in UTF-16 units like Kotlin's `String.length`.
let messageMaxLength = 2_000

/// The counter shows from 90% of the limit, as on desktop.
let messageCounterFrom = 1_800

let quickReactions = ["👍", "❤️", "😂", "😮", "😢"]

/// A run of message text: plain, or an http(s) link.
struct TextPart: Hashable, Sendable {
    let text: String
    var url: String?

    init(_ text: String, _ url: String? = nil) {
        self.text = text
        self.url = url
    }
}

/// Splits `text` into plain runs and http(s) links, as desktop finds them: trailing punctuation
/// isn't part of a link, and a closing parenthesis only is when the link opened one.
func textParts(_ text: String) -> [TextPart] {
    let source = text as NSString
    var parts: [TextPart] = []
    var cursor = 0
    for match in linkPattern.matches(in: text, range: NSRange(location: 0, length: source.length)) {
        let url = trimLink(source.substring(with: match.range))
        let urlLength = (url as NSString).length
        if urlLength <= ("https://" as NSString).length { continue }
        let start = match.range.location
        if start > cursor { parts.append(TextPart(source.substring(with: NSRange(location: cursor, length: start - cursor)))) }
        parts.append(TextPart(url, url))
        cursor = start + urlLength
    }
    if cursor < source.length { parts.append(TextPart(source.substring(from: cursor))) }
    return parts
}

private func trimLink(_ raw: String) -> String {
    var url = raw
    while let last = url.last {
        if trailingPunctuation.contains(last) {
            url.removeLast()
        } else if last == ")" && url.count(where: { $0 == ")" }) > url.count(where: { $0 == "(" }) {
            url.removeLast()
        } else {
            return url
        }
    }
    return url
}

/// Java's `\s` is ASCII whitespace only, so a link runs up to the first of these.
private let linkPattern = try! NSRegularExpression(
    pattern: "https?://[^ \\t\\n\\x0B\\f\\r<>\"]+",
    options: [.caseInsensitive]
)
private let trailingPunctuation: Set<Character> = [".", ",", "!", "?", ";", ":", "'", "\"", "]", "}", "*"]

/// The host of `url`, lowercased, without credentials or port-less path: what "Don't ask again" trusts.
func linkHost(_ url: String) -> String {
    url.substringAfter("://").substringBefore("/").substringBefore("?").substringBefore("#").substringAfter("@").lowercased()
}

private extension String {
    /// Kotlin's `substringAfter`: the whole string when `delimiter` isn't in it.
    func substringAfter(_ delimiter: String) -> String {
        guard let range = range(of: delimiter) else { return self }
        return String(self[range.upperBound...])
    }

    /// Kotlin's `substringBefore`: the whole string when `delimiter` isn't in it.
    func substringBefore(_ delimiter: String) -> String {
        guard let range = range(of: delimiter) else { return self }
        return String(self[..<range.lowerBound])
    }
}

/// How many emoji `text` is made of, or 0 if it has anything else. Messages of only emoji drop the
/// bubble and grow, as on desktop.
func emojiOnlyCount(_ text: String) -> Int {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return 0 }
    var count = 0
    var joined = false
    for scalar in trimmed.unicodeScalars {
        let point = scalar.value
        if point == zwj {
            joined = true
        } else if point == vs16 || skinTones.contains(point) || tags.contains(point) || point == keycap || isJavaWhitespace(scalar) {
            continue
        } else if isPictograph(point) {
            if !joined { count += 1 }
            joined = false
        } else {
            return 0
        }
    }
    return count
}

private func isPictograph(_ point: UInt32) -> Bool {
    (0x1F000...0x1FAFF).contains(point) || (0x2600...0x27BF).contains(point) || (0x2300...0x23FF).contains(point)
        || (0x2B00...0x2BFF).contains(point) || (0x2190...0x21FF).contains(point) || point == 0x00A9 || point == 0x00AE
        || point == 0x203C || point == 0x2049 || point == 0x2122 || point == 0x2139 || point == 0x3030 || point == 0x303D
        || point == 0x3297 || point == 0x3299
}

/// Java's `Character.isWhitespace`: Unicode spaces but the non-breaking ones, plus the ASCII
/// separators U+001C–U+001F.
private func isJavaWhitespace(_ scalar: Unicode.Scalar) -> Bool {
    let point = scalar.value
    if (0x1C...0x1F).contains(point) { return true }
    if point == 0x00A0 || point == 0x2007 || point == 0x202F { return false }
    return scalar.properties.isWhitespace
}

private let zwj: UInt32 = 0x200D
private let vs16: UInt32 = 0xFE0F
private let keycap: UInt32 = 0x20E3
private let skinTones: ClosedRange<UInt32> = 0x1F3FB...0x1F3FF
private let tags: ClosedRange<UInt32> = 0xE0020...0xE007F

/// One picker entry; `name` is what search matches.
struct EmojiEntry: Hashable, Sendable {
    let char: String
    let name: String
}

enum EmojiCategory: String, CaseIterable, Sendable {
    case recent, people, nature, activity, travel, objects, symbols
}

/// The picker's emoji by category, a gaming-leaning cut of each Unicode group.
let emojiCatalog: [EmojiCategory: [EmojiEntry]] = [
    .people: emojiEntries(
        "😀 grinning|😃 smiley|😄 smile|😁 grin|😆 laughing|😅 sweat smile|🤣 rofl|😂 joy laughing tears|🙂 slight smile|" +
            "😉 wink|😊 blush|😇 innocent|🥰 hearts|😍 heart eyes|🤩 star struck|😘 kiss|😋 yum|😜 tongue wink|🤔 thinking|" +
            "🤨 raised eyebrow|😐 neutral|😏 smirk|😴 sleeping|😎 cool sunglasses|🥲 smile tear|😢 cry sad|😭 sob|😤 triumph|" +
            "😡 angry|🤯 mind blown|😱 scream|🥶 cold|💀 skull dead|👍 thumbs up like|👎 thumbs down|👏 clap|🙌 raised hands|" +
            "🤝 handshake|🙏 pray thanks|💪 muscle|👀 eyes|👋 wave hi"
    ),
    .nature: emojiEntries(
        "🐶 dog|🐱 cat|🦊 fox|🐻 bear|🐼 panda|🐸 frog|🐧 penguin|🐉 dragon|🦖 t-rex dinosaur|🐍 snake|🌵 cactus|🌲 tree|" +
            "🍀 clover luck|🌸 blossom flower|🌙 moon|⭐ star|🔥 fire lit|🌈 rainbow|❄️ snowflake|🍕 pizza|🍔 burger|🍟 fries|" +
            "🌮 taco|🍜 ramen noodles|🍩 donut|🍪 cookie|☕ coffee|🧋 bubble tea|🍺 beer|🍉 watermelon|🍓 strawberry|🥑 avocado"
    ),
    .activity: emojiEntries(
        "🎮 video game controller|🕹️ joystick|👾 alien monster|🎯 bullseye|🎲 dice|♟️ chess|🃏 joker card|🏆 trophy|" +
            "🥇 gold medal|🏅 medal|⚽ soccer football|🏀 basketball|🏈 american football|⚾ baseball|🎾 tennis|🏐 volleyball|" +
            "🎳 bowling|🏓 ping pong|🥊 boxing|🛹 skateboard|🎸 guitar|🎧 headphones|🎤 microphone|🎬 clapper movie|" +
            "🎨 art palette|🎉 party|🎊 confetti|🎁 gift|🎈 balloon|⚔️ swords|🛡️ shield|🏹 bow arrow"
    ),
    .travel: emojiEntries(
        "🚗 car|🏎️ race car|🚀 rocket|✈️ airplane|🚁 helicopter|🚂 train|🚢 ship|🛸 ufo|🗺️ map|🏝️ island|🏔️ mountain|" +
            "🌋 volcano|🏰 castle|🏯 japanese castle|🗼 tower|🌃 night city|🌅 sunrise|🎡 ferris wheel|🏠 house home|" +
            "⛺ tent camping|🌍 earth globe|🌌 milky way|🏁 checkered flag|⛽ fuel"
    ),
    .objects: emojiEntries(
        "💡 bulb idea|💻 laptop|🖥️ desktop computer|⌨️ keyboard|🖱️ mouse|📱 phone|🎙️ studio mic|📷 camera|🔋 battery|" +
            "🔌 plug|💾 floppy save|💿 disc|📦 package|🔑 key|🗝️ old key|🔒 lock|🧩 puzzle|🪄 wand magic|💎 gem|" +
            "💰 money bag|⏰ alarm clock|⌛ hourglass|📌 pin|✏️ pencil|📚 books|🧪 test tube|🔧 wrench|🔨 hammer"
    ),
    .symbols: emojiEntries(
        "❤️ red heart love|🧡 orange heart|💛 yellow heart|💚 green heart|💙 blue heart|💜 purple heart|🖤 black heart|" +
            "🤍 white heart|💔 broken heart|💯 hundred|✨ sparkles|💥 boom|💤 zzz sleep|💢 anger|❗ exclamation|❓ question|" +
            "✅ check yes|❌ cross no|⚠️ warning|🚫 no entry|♻️ recycle|🔁 repeat|➕ plus|🆗 ok|🆕 new|🔝 top|⬆️ up arrow|⬇️ down arrow"
    ),
]

/// Every emoji in the catalogue once, in category order (Kotlin's `values.flatten().distinctBy`).
let allEmoji: [EmojiEntry] = {
    var seen = Set<String>()
    return EmojiCategory.allCases.flatMap { emojiCatalog[$0] ?? [] }.filter { seen.insert($0.char).inserted }
}()

/// Recent picks start as these, like desktop's.
let defaultRecentEmoji = ["👍", "❤️", "😂", "😮", "😢", "🔥", "🎮", "💀", "😭", "🙏", "👀", "✨", "🤝", "💯", "😎", "🥲"]

func emojiEntry(_ char: String) -> EmojiEntry {
    allEmoji.first { $0.char == char } ?? EmojiEntry(char: char, name: char)
}

private func emojiEntries(_ spec: String) -> [EmojiEntry] {
    spec.split(separator: "|").map { item in
        let space = item.firstIndex(of: " ") ?? item.endIndex
        return EmojiEntry(char: String(item[..<space]), name: String(item[space...].dropFirst()))
    }
}
