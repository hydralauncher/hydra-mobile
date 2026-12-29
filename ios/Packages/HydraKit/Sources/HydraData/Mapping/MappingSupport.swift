import Foundation
import HydraModel
import HydraNetwork

// Shared helpers of Android's `Mappers.kt` (core/data/.../network/Mappers.kt). The mappers are
// split by domain across `HydraData/Mapping`; every Kotlin function exists exactly once.
// Style: Kotlin extension functions on DTOs are `extension FooDTO { func toModel() }`, Kotlin
// top-level functions are free `internal` functions. Nothing in Mappers.kt is public on Android,
// so nothing here is public.

let steamAssets = "https://shared.steamstatic.com/store_item_assets/steam/apps"

/// Same fallback the desktop uses when an entry has no cover (can 404 for older games).
func fallbackCover(shop: String, objectId: String, _ alternatives: String?...) -> String {
    if shop == "steam" {
        return "\(steamAssets)/\(objectId)/library_600x900_2x.jpg"
    }
    return alternatives.first { $0.nonBlank != nil }.flatMap { $0 } ?? ""
}

func steamHero(objectId: String) -> String {
    "\(steamAssets)/\(objectId)/library_hero.jpg"
}

/// `2005-10-18` as the device locale writes it ("Oct 18, 2005"); anything else is kept as sent.
func displayDate(_ value: String, locale: Locale = .current) -> String {
    let parts = value.split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
          parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
          let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
    else { return value }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    // LocalDate.parse rejects days a month doesn't have (2005-02-30), so check the round trip.
    guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
          calendar.dateComponents([.year, .month, .day], from: date) == DateComponents(year: year, month: month, day: day)
    else { return value }
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.locale = locale
    formatter.dateStyle = .medium
    formatter.timeStyle = .none
    return formatter.string(from: date)
}

/// The device's base language ("pt" on pt-BR). The BCP 47 tag, not the legacy language code, so
/// Indonesian and Hebrew read `id` and `he`.
func deviceLanguage() -> String {
    DeviceLocale.current.identifier(.bcp47).substringBefore("-").lowercased()
}

/// The machine translation of a review or reply into `language`, as desktop picks it: only when
/// the author wrote in another base language (pt-BR and pt count as the same) and the API has
/// that translation. Nil means show the original.
func translationFor(_ translations: [String: String], detectedLanguage: String?, language: String) -> String? {
    guard let source = detectedLanguage?.substringBefore("-").lowercased(), !source.isBlank else { return nil }
    let target = language.substringBefore("-").lowercased()
    if source == target { return nil }
    return translations[target].flatMap { $0.isBlank ? nil : $0 }
}

func voteOf(hasUpvoted: Bool, hasDownvoted: Bool) -> Vote? {
    if hasUpvoted { return .up }
    if hasDownvoted { return .down }
    return nil
}

extension Vote {
    var apiValue: String {
        switch self {
        case .up: "upvote"
        case .down: "downvote"
        }
    }
}

func visibilityOf(_ value: String?) -> ProfileVisibility {
    switch value {
    case "FRIENDS": .friendsOnly
    case "PRIVATE": .private
    default: .public
    }
}

func commentsPolicyOf(_ value: String?) -> CommentsPolicy? {
    switch value {
    case "EVERYONE": .everyone
    case "FRIENDS": .friends
    case "NOBODY": .nobody
    default: nil
    }
}

extension CommentsPolicy {
    var apiValue: String {
        switch self {
        case .everyone: "EVERYONE"
        case .friends: "FRIENDS"
        case .nobody: "NOBODY"
        }
    }
}

extension ProfileVisibility {
    var apiValue: String {
        switch self {
        case .public: "PUBLIC"
        case .friendsOnly: "FRIENDS"
        case .private: "PRIVATE"
        }
    }
}

/// Epoch millis of an ISO-8601 instant; 0 when it doesn't parse (Kotlin's `parseInstant`).
func parseInstant(_ value: String) -> Int64 {
    guard let date = HydraDates.parse(value) else { return 0 }
    return Int64((date.timeIntervalSince1970 * 1000).rounded())
}

/// Kotlin's `System.currentTimeMillis()`.
func currentTimeMillis() -> Int64 {
    Int64((Date().timeIntervalSince1970 * 1000).rounded())
}

/// Order matters: `&amp;` goes first, as in Kotlin's map, so `&amp;lt;` ends up as `<`.
private let namedEntities: [(String, String)] = [
    ("&amp;", "&"), ("&quot;", "\""), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "),
]

/// Plain review text as the HTML the desktop's editor posts: one paragraph per line.
func reviewHtml(_ text: String) -> String {
    text.trimmed.kotlinLines.map { line in
        let escaped = line.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return "<p>\(escaped)</p>"
    }.joined()
}

/// Steam descriptions are HTML-ish; keep the text, drop tags, decode entities.
func plainText(_ html: String) -> String {
    var text = html.replacing(/<br[ \t\n\u{0B}\u{0C}\r]*\/?>/.ignoresCase(), with: "\n").replacing(/<[^>]+>/, with: "")
    text = text.replacing(/&#(x?[0-9a-fA-F]+);/) { match in
        let raw = String(match.output.1)
        let code = raw.hasPrefix("x") ? Int(raw.dropFirst(), radix: 16) : Int(raw)
        if let code, let scalar = Unicode.Scalar(UInt32(truncatingIfNeeded: code)), code >= 0 {
            return String(Character(scalar))
        }
        return String(match.output.0)
    }
    for (entity, value) in namedEntities {
        text = text.replacingOccurrences(of: entity, with: value)
    }
    return text.trimmed
}

/// Steam store language names ("brazilian", "schinese"...) for the device locale.
func steamLanguage(locale: Locale = DeviceLocale.current) -> String {
    let region = locale.region?.identifier
    switch locale.language.languageCode?.identifier {
    case "pt": return region == "BR" ? "brazilian" : "portuguese"
    case "es": return region == "ES" ? "spanish" : "latam"
    case "zh": return region == "TW" || region == "HK" ? "tchinese" : "schinese"
    case "ko": return "koreana"
    case "ja": return "japanese"
    case "fr": return "french"
    case "de": return "german"
    case "it": return "italian"
    case "ru": return "russian"
    case "pl": return "polish"
    case "tr": return "turkish"
    case "uk": return "ukrainian"
    default: return "english"
    }
}

// MARK: - Kotlin string helpers

extension String {
    /// Kotlin's `isBlank()`.
    var isBlank: Bool { allSatisfy { $0.isWhitespace } }

    /// Kotlin's `trim()`.
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Kotlin's `substringBefore(delimiter)`: the whole string when it has none.
    func substringBefore(_ delimiter: String) -> String {
        guard let range = range(of: delimiter) else { return self }
        return String(self[..<range.lowerBound])
    }

    /// Kotlin's `lines()`: splits on `\r\n`, `\n` and `\r`, keeping empty lines.
    var kotlinLines: [String] {
        replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
    }

    /// Kotlin's `String.compareTo`: UTF-16 code units, which differs from Swift's ordering outside ASCII.
    func kotlinLess(than other: String) -> Bool {
        utf16.lexicographicallyPrecedes(other.utf16)
    }
}

extension String {
    /// Kotlin's `takeIf { it.isNotBlank() }`.
    var nonBlank: String? { isBlank ? nil : self }
}

extension Collection {
    /// Kotlin's `takeIf { it.isNotEmpty() }`.
    var nonEmpty: Self? { isEmpty ? nil : self }
}

extension Optional where Wrapped == String {
    /// Kotlin's `takeIf { it.isNotBlank() }`.
    var nonBlank: String? {
        guard let self, !self.isBlank else { return nil }
        return self
    }
}

extension Optional where Wrapped: Collection {
    /// Kotlin's `takeIf { it.isNotEmpty() }`.
    var nonEmpty: Wrapped? {
        guard let self, !self.isEmpty else { return nil }
        return self
    }
}

// MARK: - Hydra Cloud subscription

extension MeDTO {
    /// When Hydra Cloud runs out, or nil without an active plan.
    func cloudExpiresAt(now: Int64 = currentTimeMillis()) -> Int64? {
        subscription?.expiresAt.map(parseInstant).flatMap { $0 > now ? $0 : nil }
    }

    func cloudSubscription(now: Int64 = currentTimeMillis()) -> CloudSubscription? {
        guard let plan = subscription,
              let expiresAt = plan.expiresAt.map(parseInstant).flatMap({ $0 > 0 ? $0 : nil })
        else { return nil }
        let active = expiresAt > now
        return CloudSubscription(expiresAt: expiresAt, active: active, renewing: active && plan.status == "active")
    }
}
