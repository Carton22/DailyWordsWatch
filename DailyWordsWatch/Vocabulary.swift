import Foundation

struct VocabWord: Identifiable, Hashable, Codable {
    let id: String
    let term: String
    let partOfSpeech: String
    let meaning: String
    let pronunciation: String
    let example: String
    let palette: String

    enum CodingKeys: String, CodingKey {
        case id
        case term
        case partOfSpeech
        case meaning
        case pronunciation
        case example
        case palette
    }

    init(
        id: String,
        term: String,
        partOfSpeech: String = "word",
        meaning: String,
        pronunciation: String = "",
        example: String = "",
        palette: String = "teal"
    ) {
        self.id = id
        self.term = term
        self.partOfSpeech = partOfSpeech
        self.meaning = meaning
        self.pronunciation = pronunciation
        self.example = example
        self.palette = palette
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        self.term = try container.decodeIfPresent(String.self, forKey: .term) ?? ""
        self.partOfSpeech = try container.decodeIfPresent(String.self, forKey: .partOfSpeech) ?? "word"
        self.meaning = try container.decodeIfPresent(String.self, forKey: .meaning) ?? ""
        self.pronunciation = try container.decodeIfPresent(String.self, forKey: .pronunciation) ?? ""
        self.example = try container.decodeIfPresent(String.self, forKey: .example) ?? ""
        self.palette = try container.decodeIfPresent(String.self, forKey: .palette) ?? "teal"
    }
}

private struct VocabularyPayload: Codable {
    let source: VocabularySource?
    let words: [VocabWord]
}

private struct VocabularySource: Codable {
    let type: String
    let title: String
    let notionPageID: String
    let notionURL: String
    let exportedAt: String
}

enum VocabularyBank {
    static let sourcePageID = "54a15ea0-9470-401c-924d-92ec468d4aaa"
    static let sourcePageURL = "https://www.notion.so/54a15ea09470401c924d92ec468d4aaa"

    static let remoteSourceURLString = "https://daily-words-watch.vercel.app/VocabularySource.json"

    static func words(for date: Date = Date(), count: Int = 5, calendar: Calendar = .current) -> [VocabWord] {
        words(from: initialWords(), for: date, count: count, calendar: calendar)
    }

    static func words(
        from vocabulary: [VocabWord],
        for date: Date = Date(),
        count: Int = 5,
        calendar: Calendar = .current
    ) -> [VocabWord] {
        guard !vocabulary.isEmpty else { return [] }

        let dayNumber = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        let requestedCount = min(count, vocabulary.count)
        let start = (dayNumber * 11) % vocabulary.count
        let stride = 17

        var picks: [VocabWord] = []
        var usedIndexes = Set<Int>()

        for offset in 0..<(vocabulary.count * 2) {
            let index = (start + offset * stride) % vocabulary.count
            guard usedIndexes.insert(index).inserted else { continue }
            picks.append(vocabulary[index])
            if picks.count == requestedCount {
                break
            }
        }

        return picks
    }

    static func dayKey(for date: Date = Date(), calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    static func initialWords() -> [VocabWord] {
        loadCachedWords() ?? loadBundledWords()
    }

    static func refreshRemoteWords() async throws -> [VocabWord]? {
        let trimmedURL = remoteSourceURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, let url = URL(string: trimmedURL) else { return nil }

        let (data, response) = try await URLSession.shared.data(from: url)
        if let httpResponse = response as? HTTPURLResponse,
           !(200...299).contains(httpResponse.statusCode) {
            throw VocabularyError.unexpectedStatus(httpResponse.statusCode)
        }

        let words = try decodeWords(from: data)
        guard !words.isEmpty else { throw VocabularyError.emptyRemoteVocabulary }

        try FileManager.default.createDirectory(
            at: cacheDirectoryURL,
            withIntermediateDirectories: true
        )
        try data.write(to: cachedVocabularyURL, options: [.atomic])
        return words
    }

    private static func loadCachedWords() -> [VocabWord]? {
        guard let data = try? Data(contentsOf: cachedVocabularyURL),
              let words = try? decodeWords(from: data),
              !words.isEmpty else {
            return nil
        }

        return words
    }

    private static func loadBundledWords() -> [VocabWord] {
        guard let url = Bundle.main.url(forResource: "VocabularySource", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            return fallbackWords
        }

        return (try? decodeWords(from: data)).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackWords
    }

    private static func decodeWords(from data: Data) throws -> [VocabWord] {
        let decoder = JSONDecoder()

        if let payload = try? decoder.decode(VocabularyPayload.self, from: data) {
            return normalized(payload.words)
        }

        if let words = try? decoder.decode([VocabWord].self, from: data) {
            return normalized(words)
        }

        throw VocabularyError.invalidPayload
    }

    private static func normalized(_ words: [VocabWord]) -> [VocabWord] {
        let palettes = ["coral", "mint", "blue", "gold", "plum", "teal"]
        var seen = Set<String>()

        return words.enumerated().compactMap { index, word in
            let term = word.term.trimmingCharacters(in: .whitespacesAndNewlines)
            let meaning = word.meaning.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !term.isEmpty, !meaning.isEmpty else { return nil }

            let stableID = word.id.isEmpty ? slug(term) : word.id
            guard seen.insert(stableID).inserted else { return nil }

            return VocabWord(
                id: stableID,
                term: term,
                partOfSpeech: word.partOfSpeech.isEmpty ? "word" : word.partOfSpeech,
                meaning: meaning,
                pronunciation: word.pronunciation,
                example: word.example,
                palette: word.palette.isEmpty ? palettes[index % palettes.count] : word.palette
            )
        }
    }

    private static func slug(_ value: String) -> String {
        value
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
    }

    private static var cacheDirectoryURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DailyWordsWatch", isDirectory: true)
    }

    private static var cachedVocabularyURL: URL {
        cacheDirectoryURL.appendingPathComponent("VocabularySource.cached.json")
    }

    private static let fallbackWords: [VocabWord] = [
        VocabWord(id: "vilify", term: "vilify", meaning: "诽谤，中伤", palette: "coral"),
        VocabWord(id: "bolster", term: "bolster", meaning: "支持，加强", palette: "mint"),
        VocabWord(id: "astute", term: "astute", meaning: "精明的，敏锐的", palette: "blue"),
        VocabWord(id: "brevity", term: "brevity", meaning: "简短，简洁", palette: "gold"),
        VocabWord(id: "indelible", term: "indelible", meaning: "难以磨灭的，永久的", palette: "plum")
    ]
}

enum VocabularyError: LocalizedError {
    case invalidPayload
    case emptyRemoteVocabulary
    case unexpectedStatus(Int)

    var errorDescription: String? {
        switch self {
        case .invalidPayload:
            return "The vocabulary JSON could not be decoded."
        case .emptyRemoteVocabulary:
            return "The remote vocabulary did not contain any words."
        case .unexpectedStatus(let statusCode):
            return "The vocabulary server returned HTTP \(statusCode)."
        }
    }
}
