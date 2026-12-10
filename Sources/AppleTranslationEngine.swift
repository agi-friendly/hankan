import AppKit
import SwiftUI
import Translation

/// Owned by a single result view. The session never escapes translationTask's lifetime.
@MainActor
final class AppleTranslationEngine: ObservableObject, TranslationEngine {
    typealias AvailabilityCheck = (TranslationLanguage, TranslationLanguage) async -> LanguageAvailability.Status
    private let availability: AvailabilityCheck
    private let allowLanguageDownload: Bool
    init(allowLanguageDownload: Bool = true, availability: @escaping AvailabilityCheck = { source, target in
        await LanguageAvailability().status(from: Locale.Language(identifier: source.code),
                                            to: Locale.Language(identifier: target.code))
    }) {
        self.availability = availability
        self.allowLanguageDownload = allowLanguageDownload
    }

    struct Request: Identifiable {
        let id: UUID
        let text: String
        let source: TranslationLanguage
        let target: TranslationLanguage
        let needsDownload: Bool
    }
    @Published private(set) var request: Request?
    @Published private(set) var configuration: TranslationSession.Configuration?
    @Published private(set) var started = false

    func start(id: UUID) {
        guard let request, request.id == id, !started else { return }
        started = true
        configuration = TranslationSession.Configuration(source: Locale.Language(identifier: request.source.code),
                                                          target: Locale.Language(identifier: request.target.code))
    }
    private var pending: (id: UUID, continuation: CheckedContinuation<String, Error>)?
    private(set) var preparingLanguages = false
    var onPreparationChanged: ((Bool) -> Void)?

    func translate(_ text: String, from: TranslationLanguage, to: TranslationLanguage) async throws -> String {
        try Task.checkCancellation()
        let status = await availability(from, to)
        try Task.checkCancellation()
        guard status != .unsupported else { throw AppleEngineError.unsupported }
        guard status == .installed || allowLanguageDownload else { throw AppleEngineError.declined }
        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled { continuation.resume(throwing: CancellationError()); return }
                cancel()
                pending = (id, continuation)
                preparingLanguages = status == .supported
                onPreparationChanged?(preparingLanguages)
                request = Request(id: id, text: text, source: from, target: to, needsDownload: preparingLanguages)
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finish(id: id, result: .failure(CancellationError())) }
        }
    }

    func finish(id: UUID, result: Result<String, Error>) {
        guard let pending, pending.id == id else { return }
        self.pending = nil
        request = nil
        configuration = nil
        started = false
        preparingLanguages = false
        onPreparationChanged?(false)
        pending.continuation.resume(with: result)
    }

    func cancel() {
        if let pending { finish(id: pending.id, result: .failure(CancellationError())) }
    }
}

enum AppleEngineError: LocalizedError {
    case unsupported, failed, declined, preparationFailed
    var errorDescription: String? {
        switch self {
        case .unsupported: return "Apple 번역이 지원하지 않는 언어쌍이야. 원문은 복사할 수 있어."
        case .failed: return "Apple 번역을 완료하지 못했어. 원문은 그대로 남아 있어."
        case .preparationFailed: return "언어 팩을 준비하지 못했어. 원문은 복사할 수 있어."
        case .declined: return "언어 팩 준비를 건너뛰었어. 원문은 복사할 수 있어."
        }
    }
}

@MainActor
struct AppleTranslationHost: View {
    @ObservedObject var engine: AppleTranslationEngine
    var body: some View {
        Group {
            if let request = engine.request {
                AppleTranslationTaskView(request: request, engine: engine).id(request.id)
            } else {
                Text("Apple 기본 번역 · 원문은 항상 복사 가능").font(.caption)
            }
        }
        .padding(8)
    }
}

@MainActor
private struct AppleTranslationTaskView: View {
    let request: AppleTranslationEngine.Request
    @ObservedObject var engine: AppleTranslationEngine
    var body: some View {
        HStack {
            if request.needsDownload && !engine.started {
                Text("\(request.source.displayName) → \(request.target.displayName) 언어 팩 필요").font(.caption)
                Button("언어 팩 준비") { engine.start(id: request.id) }
                Button("건너뛰기") { engine.finish(id: request.id, result: .failure(AppleEngineError.declined)) }
            } else {
                Text(request.needsDownload ? "시스템 언어 팩 안내를 확인해줘" : "Apple 번역 중…").font(.caption)
                Button("중지") { engine.cancel() }
            }
        }
        .onAppear { if !request.needsDownload { engine.start(id: request.id) } }
        .translationTask(engine.configuration) { session in
            do {
                if request.needsDownload {
                    do { try await session.prepareTranslation() }
                    catch {
                        engine.finish(id: request.id, result: .failure(AppleEngineError.preparationFailed))
                        return
                    }
                }
                try Task.checkCancellation()
                let response = try await session.translate(request.text)
                try Task.checkCancellation()
                guard !response.targetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw AppleEngineError.failed
                }
                engine.finish(id: request.id, result: .success(response.targetText))
            } catch is CancellationError {
                engine.finish(id: request.id, result: .failure(CancellationError()))
            } catch {
                // Framework errors may carry input text; expose only our fixed error message.
                engine.finish(id: request.id, result: .failure(AppleEngineError.failed))
            }
        }
        .onDisappear { engine.finish(id: request.id, result: .failure(CancellationError())) }
    }
}
