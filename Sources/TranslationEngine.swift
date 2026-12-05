import Foundation

/// Capture and OCR never depend on a concrete translation engine.
@MainActor
protocol TranslationEngine {
    func translate(_ text: String, from: TranslationLanguage, to: TranslationLanguage) async throws -> String
    func cancel()
}

@MainActor
final class OMLXTranslationEngine: TranslationEngine {
    private let settings: TranslationSettings
    init(settings: TranslationSettings) { self.settings = settings }
    func translate(_ text: String, from: TranslationLanguage, to: TranslationLanguage) async throws -> String {
        var snapshot = settings
        snapshot.targetLanguage = to
        return try await TranslationCore.translate(text, sourceLanguage: from, settings: snapshot)
    }
    func cancel() {} // URLSession cancellation follows the caller's Task.
}

struct RecognizedBlock {
    let id: Int
    let source: String
    let bounds: CGRect
}

struct RecognizedDocument {
    let version: UUID
    let blocks: [RecognizedBlock]
    var text: String { blocks.map(\.source).joined(separator: "\n") }
}

/// A request has both document identity and generation; retries cannot publish stale results.
struct ResultVersion: Equatable {
    let document: UUID
    let generation: UUID
}

struct TranslationResults {
    let document: RecognizedDocument
    private(set) var version: ResultVersion
    private let translatedBlockIDs: Set<Int>
    private(set) var apple: [Int: String] = [:]
    private(set) var local: [Int: String] = [:]
    init(document: RecognizedDocument, translatedBlockIDs: Set<Int>? = nil) {
        self.document = document
        self.translatedBlockIDs = translatedBlockIDs ?? Set(document.blocks.map(\.id))
        version = ResultVersion(document: document.version, generation: UUID())
    }
    mutating func begin() -> ResultVersion {
        version = ResultVersion(document: document.version, generation: UUID())
        return version
    }
    @discardableResult
    mutating func accept(_ text: String, blockID: Int, version incoming: ResultVersion, localAI: Bool) -> Bool {
        guard incoming == version, translatedBlockIDs.contains(blockID), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if localAI { local[blockID] = text } else { apple[blockID] = text }
        return true
    }
    func text(for id: Int) -> String? { local[id] ?? apple[id] }
}

/// Short Latin labels/product names are not enough evidence for automatic translation.
enum TranslationEligibility {
    static func sourceLanguage(for text: String, target: TranslationLanguage) -> TranslationLanguage? {
        let words = text.split(whereSeparator: { $0.isWhitespace })
        let latinOnly = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
            .allSatisfy { (65...90).contains($0.value) || (97...122).contains($0.value) }
        if latinOnly && words.count < 2 { return nil }
        guard let language = LanguageDetection.detect(text), language != target else { return nil }
        return language
    }
}
