#if !HANKAN_CLT_TESTS
import XCTest
#endif
import AppKit
import SwiftUI
#if !HANKAN_CLT_TESTS
@testable import HankanKit
#endif

final class HankanTests: XCTestCase {
    func testLiveTranslationRejectsLateResultsAndKeepsExactMatches() throws {
        var state = LiveTranslationState()
        let paragraph = OverlayParagraph(id: 0, source: "The first message.", sourceLanguage: .english,
                                         bounds: .zero, lineBounds: [])
        let first = try XCTUnwrap(state.observe([paragraph.source]))
        XCTAssertNil(state.observe([paragraph.source]))
        let second = try XCTUnwrap(state.observe(["The new message."]))
        XCTAssertFalse(state.isCurrent(first))
        XCTAssertTrue(state.isCurrent(second))
        state.remember("late", paragraph: paragraph, generation: first)
        XCTAssertNil(state.cached(paragraph))
        state.remember("current", paragraph: paragraph, generation: second)
        XCTAssertEqual(state.cached(paragraph), "current")
        let otherLanguage = OverlayParagraph(id: 0, source: paragraph.source, sourceLanguage: .japanese,
                                             bounds: .zero, lineBounds: [])
        XCTAssertNil(state.cached(otherLanguage))
        state.stop()
        XCTAssertFalse(state.isCurrent(second))
        state.remember("after stop", paragraph: paragraph, generation: second)
        XCTAssertNil(state.cached(paragraph))
        XCTAssertNil(state.observe(["after stop"]))
    }

    func testLiveDragClampsToDisplayAndResizeKeepsTopLeft() {
        let region = LiveRegion(displayID: 42, displayFrame: CGRect(x: -1000, y: 200, width: 1000, height: 800),
                                selection: CGRect(x: 100, y: 200, width: 250, height: 150), pixelScale: 2)
        let moved = region.adjusted(.move, dx: 2000, dy: -2000)
        XCTAssertEqual(moved.selection, CGRect(x: 750, y: 0, width: 250, height: 150))
        XCTAssertEqual(moved.sourceRect, CGRect(x: 750, y: 650, width: 250, height: 150))
        let grown = region.adjusted(.resize, dx: 30, dy: -40)
        XCTAssertEqual(grown.selection, CGRect(x: 100, y: 160, width: 280, height: 190))
        XCTAssertEqual(grown.sourceRect.origin, region.sourceRect.origin)
        let tiny = region.adjusted(.resize, dx: -1000, dy: 1000)
        XCTAssertEqual(tiny.selection.size, CGSize(width: 8, height: 8))
        XCTAssertFalse(tiny.gripFrames.contains { $0.contains(CGPoint(x: tiny.desktopRect.midX, y: tiny.desktopRect.midY)) })
        XCTAssertEqual(region.adjusted(.resize, dx: 2000, dy: -2000).selection,
                       CGRect(x: 100, y: 0, width: 900, height: 350))
        let center = CGPoint(x: region.desktopRect.midX, y: region.desktopRect.midY)
        XCTAssertFalse(region.gripFrames.contains { $0.contains(center) })
        XCTAssertEqual(region.gripFrames.count, 5)
    }

    func testLiveAreaChangeRejectsOldResultButKeepsExactCache() throws {
        let paragraph = OverlayParagraph(id: 0, source: "The first message.", sourceLanguage: .english,
                                         bounds: .zero, lineBounds: [])
        var state = LiveTranslationState()
        let first = try XCTUnwrap(state.observe([paragraph.source]))
        state.remember("saved", paragraph: paragraph, generation: first)
        state.invalidateArea()
        XCTAssertFalse(state.isCurrent(first))
        state.remember("stale", paragraph: paragraph, generation: first)
        XCTAssertEqual(state.cached(paragraph), "saved")
        let after = try XCTUnwrap(state.observe([paragraph.source]))
        XCTAssertTrue(state.isCurrent(after))
        XCTAssertFalse(first == after)
    }

    func testLiveRegionKeepsSecondaryDisplayCoordinatesAndRetinaScaleSeparate() {
        let region = LiveRegion(displayID: 42, displayFrame: CGRect(x: -1440, y: 220, width: 1440, height: 900),
                                selection: CGRect(x: 40, y: 60, width: 100, height: 50), pixelScale: 2)
        XCTAssertEqual(region.displayID, 42)
        XCTAssertEqual(region.sourceRect, CGRect(x: 40, y: 790, width: 100, height: 50))
        XCTAssertEqual(region.desktopRect, CGRect(x: -1400, y: 280, width: 100, height: 50))
        XCTAssertEqual(region.pixelSize, CGSize(width: 200, height: 100))
    }

    @MainActor
    func testLiveAppleEngineDoesNotRequestUninstalledLanguagePack() async {
        let engine = AppleTranslationEngine(allowLanguageDownload: false, availability: { _, _ in .supported })
        do {
            _ = try await engine.translate("A new sentence.", from: .english, to: .korean)
            XCTFail("Expected missing language pack to be skipped")
        } catch {
            XCTAssertNil(engine.request)
            XCTAssertNil(engine.configuration)
            XCTAssertFalse(engine.preparingLanguages)
        }
    }

    func testResultVersionsAndFallback() {
        let document = RecognizedDocument(version: UUID(), blocks: [
            RecognizedBlock(id: 0, source: "source", bounds: .zero),
            RecognizedBlock(id: 1, source: "https://example.com", bounds: .zero)
        ])
        var results = TranslationResults(document: document)
        let apple = results.begin()
        XCTAssertTrue(results.accept("base", blockID: 0, version: apple, localAI: false))
        let retry = results.begin()
        XCTAssertFalse(results.accept("late", blockID: 0, version: apple, localAI: false))
        XCTAssertFalse(results.accept("", blockID: 0, version: retry, localAI: true))
        XCTAssertEqual(results.text(for: 0), "base")
        XCTAssertEqual(results.document.text, "source\nhttps://example.com")
        XCTAssertTrue(results.accept("local", blockID: 0, version: retry, localAI: true))
        XCTAssertEqual(results.text(for: 0), "local")
        XCTAssertEqual(results.apple[0], "base")
        let other = ResultVersion(document: UUID(), generation: retry.generation)
        XCTAssertFalse(results.accept("foreign", blockID: 0, version: other, localAI: true))
    }

    @MainActor
    func testCropCoordinateConversionAndClipping() throws {
        let image = syntheticImage()
        let crop = try ScreenCapture.crop(image, selection: NSRect(x: 10, y: 20, width: 30, height: 40),
                                          viewSize: NSSize(width: 600, height: 300))
        XCTAssertEqual(crop.width, 60)
        XCTAssertEqual(crop.height, 80)
        XCTAssertThrowsError(try ScreenCapture.crop(image, selection: NSRect(x: 0, y: 0, width: 2, height: 2),
                                                    viewSize: NSSize(width: 600, height: 300)))
        let clipped = try ScreenCapture.crop(image, selection: NSRect(x: -10, y: -10, width: 40, height: 40),
                                             viewSize: NSSize(width: 600, height: 300))
        XCTAssertEqual(clipped.width, 60)
        XCTAssertEqual(clipped.height, 60)
    }

    @MainActor
    func testOCRPreservesNonTranslatedSource() throws {
        let analysis = try OverlayLayout.analyze(syntheticImage(), targetLanguage: .korean)
        XCTAssertTrue(analysis.document.text.contains("example.com"))
        XCTAssertTrue(analysis.document.text.contains("한국어"))
        XCTAssertTrue(analysis.document.text.contains("12345"))
        XCTAssertTrue(analysis.document.text.contains("Hello"))
        XCTAssertFalse(analysis.paragraphs.contains { $0.source.contains("example.com") })
        XCTAssertFalse(analysis.paragraphs.contains { $0.sourceLanguage == .korean })
        XCTAssertFalse(analysis.document.blocks.isEmpty)
    }

    func testLanguageConservatism() {
        XCTAssertEqual(LanguageDetection.detect("이미 한국어로 쓰인 문장입니다."), .korean)
        XCTAssertNil(LanguageDetection.detect("12345"))
        XCTAssertNil(TranslationEligibility.sourceLanguage(for: "SuperWidget", target: .korean))
        XCTAssertNil(LanguageDetection.detect("商品 SuperWidget"))
    }

    @MainActor
    func testEngineContractNeedsNoCapture() async throws {
        let engine: any TranslationEngine = FakeEngine()
        let result = try await engine.translate("synthetic", from: .english, to: .korean)
        XCTAssertEqual(result, "synthetic-result")
        engine.cancel()
    }

    @MainActor
    func testAppleRequestCancellationAndLateCompletion() async throws {
        let engine = AppleTranslationEngine(availability: { _, _ in .supported })
        let task = Task { try await engine.translate("synthetic", from: .english, to: .korean) }
        for _ in 0..<100 where engine.request == nil { await Task.yield() }
        let id = try XCTUnwrap(engine.request?.id)
        XCTAssertTrue(engine.preparingLanguages)
        XCTAssertNil(engine.configuration) // No implicit language download.
        engine.cancel()
        do { _ = try await task.value; XCTFail("Expected cancellation") }
        catch is CancellationError {} catch { XCTFail("Unexpected error") }
        engine.finish(id: id, result: .success("late"))
        XCTAssertNil(engine.request)
        XCTAssertFalse(engine.preparingLanguages)
    }

    @MainActor
    func testAppleUnsupportedDoesNotStartHost() async {
        let engine = AppleTranslationEngine(availability: { _, _ in .unsupported })
        do { _ = try await engine.translate("synthetic", from: .english, to: .korean); XCTFail("Expected unsupported") }
        catch { XCTAssertTrue(error is AppleEngineError) }
        XCTAssertNil(engine.request)
        XCTAssertNil(engine.configuration)
    }

    @MainActor
    func testMountedHostOrderOutAndDisposal() async throws {
        _ = NSApplication.shared
        let engine = AppleTranslationEngine(availability: { _, _ in .supported })
        let host = NSHostingView(rootView: AppleTranslationHost(engine: engine))
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 600, height: 100),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        // Off-screen, never made key or activated; no screen capture or real translation.
        window.orderFront(nil)
        let task = Task { try await engine.translate("synthetic", from: .english, to: .korean) }
        for _ in 0..<100 where engine.request == nil { await Task.yield() }
        _ = try XCTUnwrap(engine.request)
        try await Task.sleep(nanoseconds: 150_000_000)
        window.orderOut(nil)
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertTrue(engine.request != nil)
        XCTAssertTrue(engine.preparingLanguages)
        engine.cancel() // Same explicit ownership teardown as OverlayResultView.dispose.
        window.contentView = nil
        window.close()
        do { _ = try await task.value; XCTFail("Expected cancellation") } catch is CancellationError {}
        XCTAssertNil(engine.request)
    }

    func testEditedSourceCreatesNewDocumentWithoutInventingCoordinates() {
        let text = "This is corrected text.\n\nhttps://example.com\n한국어 원문"
        let first = OverlayLayout.editedText(text, targetLanguage: .korean)
        let second = OverlayLayout.editedText(text, targetLanguage: .korean)
        XCTAssertEqual(first.document.text, text)
        XCTAssertFalse(first.document.version == second.document.version)
        XCTAssertEqual(first.paragraphs.count, 1)
        XCTAssertEqual(first.paragraphs[0].bounds, .zero)
    }

    @MainActor
    private func syntheticImage() -> CGImage {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 600,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 1200, height: 600).fill()
        for (index, text) in ["Hello this is a complete English sentence.", "이미 한국어로 쓰인 문장입니다.", "https://example.com", "12345", "상품 SuperWidget"].enumerated() {
            (text as NSString).draw(at: NSPoint(x: 60, y: 500 - index * 90), withAttributes: [
                .font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.black
            ])
        }
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.cgImage!
    }
}

@MainActor
private final class FakeEngine: TranslationEngine {
    func translate(_ text: String, from: TranslationLanguage, to: TranslationLanguage) async throws -> String {
        "synthetic-result"
    }
    func cancel() {}
}
