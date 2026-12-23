import Foundation

/// Writes lyrics in Latin letters without translating them (あおい → aoi, 사랑해 → saranghae).
/// Everything runs offline with the transliteration built into macOS.
enum Romanizer {
    /// True when a script other than Latin needs converting.
    static func needsRomanization(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            scalar.properties.isAlphabetic && !isLatin(scalar)
        }
    }

    /// Japanese if any line has kana; kanji alone could be Chinese, which reads differently.
    static func looksJapanese(_ lines: [String]) -> Bool {
        lines.contains { line in line.unicodeScalars.contains(where: isKana) }
    }

    static func romanize(_ text: String, japanese: Bool) -> String {
        guard needsRomanization(text) else { return text }
        let latin = japanese ? japaneseToLatin(text) : genericToLatin(text)
        return tidy(latin)
    }

    // MARK: - Japanese

    /// Word-by-word reading via the Japanese tokenizer, so kanji get Japanese (not Mandarin) readings.
    private static func japaneseToLatin(_ text: String) -> String {
        let cfText = text as CFString
        let fullRange = CFRange(location: 0, length: CFStringGetLength(cfText))
        guard let tokenizer = CFStringTokenizerCreate(
            nil, cfText, fullRange, kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale
        ) else {
            return genericToLatin(text)
        }

        let ns = text as NSString
        var output = ""
        var cursor = 0
        while CFStringTokenizerAdvanceToNextToken(tokenizer) != [] {
            let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
            // Keep punctuation and spaces that sit between words.
            if range.location > cursor {
                output += ns.substring(with: NSRange(location: cursor, length: range.location - cursor))
            }
            let token = ns.substring(with: NSRange(location: range.location, length: range.length))
            let reading = particleReading(token)
                ?? (CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String)
                ?? genericToLatin(token)
            if let last = output.last, !last.isWhitespace, !"([「『\"'".contains(last) {
                output += " "
            }
            output += reading
            cursor = range.location + range.length
        }
        if cursor < ns.length {
            output += ns.substring(from: cursor)
        }
        return output
    }

    /// Readings as sung, where the dictionary reading differs: particles (は → wa) and common words.
    private static func particleReading(_ token: String) -> String? {
        switch token {
        case "は": return "wa"
        case "へ": return "e"
        case "を": return "o"
        case "私": return "watashi"
        case "こんにちは": return "konnichiwa"
        case "こんばんは": return "konbanwa"
        default: return nil
        }
    }

    // MARK: - Other scripts

    private static func genericToLatin(_ text: String) -> String {
        text.applyingTransform(.toLatin, reverse: false) ?? text
    }

    // MARK: - Cleanup

    /// Plain ASCII-style romaji: no macrons or tone marks, Japanese punctuation mapped, single spaces.
    private static func tidy(_ text: String) -> String {
        var result = text.applyingTransform(.stripDiacritics, reverse: false) ?? text
        let punctuation: [String: String] = [
            "、": ", ", "。": ". ", "！": "! ", "？": "? ", "「": "\"", "」": "\"", "『": "\"", "』": "\"",
            "・": " ", "〜": "~", "ー": "-", "（": "(", "）": ")", "　": " ", "’": "'"
        ]
        for (from, to) in punctuation {
            result = result.replacingOccurrences(of: from, with: to)
        }
        result = result.replacingOccurrences(of: "'", with: "")
        let collapsed = result.split(whereSeparator: { $0 == " " }).joined(separator: " ")
        return collapsed
            .replacingOccurrences(of: " ,", with: ",")
            .replacingOccurrences(of: " .", with: ".")
            .replacingOccurrences(of: " !", with: "!")
            .replacingOccurrences(of: " ?", with: "?")
            .trimmingCharacters(in: .whitespaces)
    }

    private static func isLatin(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 0x0250 || (0x1E00...0x1EFF).contains(scalar.value)
    }

    private static func isKana(_ scalar: Unicode.Scalar) -> Bool {
        (0x3040...0x30FF).contains(scalar.value) || (0x31F0...0x31FF).contains(scalar.value)
    }
}
