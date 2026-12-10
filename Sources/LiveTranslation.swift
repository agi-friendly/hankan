import AppKit
import CoreImage
import CoreMedia
import ScreenCaptureKit
import SwiftUI

/// Selection is in display-local AppKit points. Stream sourceRect uses top-left points;
/// only the stream output dimensions are converted to pixels.
struct LiveRegion: Equatable {
    enum Gesture { case move, resize }
    let displayID: CGDirectDisplayID
    let displayFrame: CGRect
    let selection: CGRect
    let pixelScale: CGFloat

    var sourceRect: CGRect {
        CGRect(x: selection.minX, y: displayFrame.height - selection.maxY,
               width: selection.width, height: selection.height)
    }
    var desktopRect: CGRect {
        selection.offsetBy(dx: displayFrame.minX, dy: displayFrame.minY)
    }
    var pixelSize: CGSize {
        CGSize(width: (selection.width * pixelScale).rounded(.up),
               height: (selection.height * pixelScale).rounded(.up))
    }

    func adjusted(_ gesture: Gesture, dx: CGFloat, dy: CGFloat) -> LiveRegion {
        let rect: CGRect
        switch gesture {
        case .move:
            let x = min(max(0, selection.minX + dx), displayFrame.width - selection.width)
            let y = min(max(0, selection.minY + dy), displayFrame.height - selection.height)
            rect = CGRect(x: x, y: y, width: selection.width, height: selection.height)
        case .resize:
            // Keep the top-left point fixed. AppKit's y axis goes up.
            let width = min(max(8, selection.width + dx), displayFrame.width - selection.minX)
            let height = min(max(8, selection.height - dy), selection.maxY)
            rect = CGRect(x: selection.minX, y: selection.maxY - height, width: width, height: height)
        }
        return LiveRegion(displayID: displayID, displayFrame: displayFrame, selection: rect, pixelScale: pixelScale)
    }

    /// Hit targets are actual small window frames, leaving the lens interior uncovered.
    var gripFrames: [CGRect] {
        let r = desktopRect
        let band: CGFloat = 6
        let corner: CGFloat = 16
        return [
            CGRect(x: r.minX - band, y: r.maxY - 1, width: r.width + 2 * band, height: band + 1),
            CGRect(x: r.minX - band, y: r.minY - band, width: r.width + 2 * band, height: band + 1),
            CGRect(x: r.minX - band, y: r.minY, width: band + 1, height: r.height),
            CGRect(x: r.maxX - 1, y: r.minY, width: band + 1, height: r.height),
            CGRect(x: r.maxX - min(6, r.width / 4),
                   y: r.minY + min(8, r.height / 4) - corner, width: corner, height: corner)
        ]
    }
}

/// Keep only this session's exact matches. Neither the cache nor captured text is persisted.
struct LiveTranslationState {
    private struct Key: Hashable { let source: String; let language: String }
    private var source: [String]?
    private var generation: UUID?
    private var cache: [Key: String] = [:]
    private var stopped = false

    mutating func observe(_ source: [String]) -> UUID? {
        guard !stopped, self.source != source else { return nil }
        self.source = source
        let next = UUID()
        generation = next
        return next
    }

    func isCurrent(_ id: UUID) -> Bool { generation == id }

    func cached(_ paragraph: OverlayParagraph) -> String? {
        cache[Key(source: paragraph.source, language: paragraph.sourceLanguage.code)]
    }

    mutating func remember(_ text: String, paragraph: OverlayParagraph, generation: UUID) {
        guard isCurrent(generation) else { return }
        if cache.count >= 128 { cache.removeAll() }
        cache[Key(source: paragraph.source, language: paragraph.sourceLanguage.code)] = text
    }

    mutating func invalidateArea() {
        generation = nil
        source = nil
    }

    mutating func stop() {
        stopped = true
        invalidateArea()
        cache.removeAll()
    }
}

private final class LiveFrameOutput: NSObject, SCStreamOutput, SCStreamDelegate {
    let frames: AsyncThrowingStream<CVPixelBuffer, Error>
    private let output: AsyncThrowingStream<CVPixelBuffer, Error>.Continuation

    override init() {
        (frames, output) = AsyncThrowingStream.makeStream(bufferingPolicy: .bufferingNewest(1))
        super.init()
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer,
                of type: SCStreamOutputType) {
        guard type == .screen, buffer.isValid,
              let info = (CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
                          as? [[SCStreamFrameInfo: Any]])?.first,
              let status = info[.status] as? Int, status == SCFrameStatus.complete.rawValue,
              let frame = CMSampleBufferGetImageBuffer(buffer) else { return }
        output.yield(frame)
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { output.finish(throwing: error) }
    func finish() { output.finish() }
}

@MainActor
private final class LiveGripView: NSView {
    let gesture: LiveRegion.Gesture
    var onDrag: ((LiveRegion.Gesture, CGFloat, CGFloat) -> Void)?
    var onCommit: (() -> Void)?
    private var anchor: NSPoint?
    private var dragged = false

    init(gesture: LiveRegion.Gesture) {
        self.gesture = gesture
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.systemTeal.withAlphaComponent(gesture == .resize ? 0.95 : 0.4).cgColor
        setAccessibilityLabel(gesture == .resize ? "실시간 번역 영역 크기 조절" : "실시간 번역 영역 이동")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: gesture == .resize ? .crosshair : .openHand)
    }
    override func mouseDown(with event: NSEvent) {
        anchor = NSEvent.mouseLocation
        dragged = false
    }
    override func mouseDragged(with event: NSEvent) {
        guard let anchor else { return }
        let pointer = NSEvent.mouseLocation
        let dx = pointer.x - anchor.x, dy = pointer.y - anchor.y
        guard dragged || abs(dx) + abs(dy) >= 2 else { return }
        dragged = true
        onDrag?(gesture, dx, dy)
    }
    override func mouseUp(with event: NSEvent) {
        if dragged {
            mouseDragged(with: event)
            onCommit?()
        }
        anchor = nil
        dragged = false
    }
}

@MainActor
final class LiveTranslation: NSObject, NSWindowDelegate {
    private var region: LiveRegion
    private var draftRegion: LiveRegion?
    private let visibleFrame: CGRect
    private let target: TranslationLanguage
    private let engine = AppleTranslationEngine(allowLanguageDownload: false)
    private let panel: NSPanel
    private let outline: NSPanel
    private var grips: [NSPanel] = []
    private let result = NSTextView()
    private let status = NSTextField(labelWithString: "화면을 기다리는 중…")
    private var capture: Task<Void, Never>?
    private var translation: Task<Void, Never>?
    private var state = LiveTranslationState()
    var onStop: ((String?) -> Void)?

    init(region: LiveRegion, screen: NSScreen, target: TranslationLanguage) {
        self.region = region
        self.target = target
        visibleFrame = screen.visibleFrame
        outline = NSPanel(contentRect: region.desktopRect, styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        panel = NSPanel(contentRect: Self.panelRect(beside: region.desktopRect, on: screen.visibleFrame),
                        styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        configureWindows()
        makeGrips()
    }

    private static func panelRect(beside rect: CGRect, on visible: CGRect) -> CGRect {
        let size = CGSize(width: min(420, visible.width), height: min(230, visible.height))
        let gap: CGFloat = 32
        let right = rect.maxX + gap, left = rect.minX - size.width - gap
        let above = rect.maxY + gap, below = rect.minY - size.height - gap
        let x = min(max(rect.minX, visible.minX), visible.maxX - size.width)
        let y = min(max(rect.midY - size.height / 2, visible.minY), visible.maxY - size.height)
        let origin: CGPoint
        if right + size.width <= visible.maxX { origin = CGPoint(x: right, y: y) }
        else if left >= visible.minX { origin = CGPoint(x: left, y: y) }
        else if above + size.height <= visible.maxY { origin = CGPoint(x: x, y: above) }
        else if below >= visible.minY { origin = CGPoint(x: x, y: below) }
        else { origin = CGPoint(x: visible.maxX - size.width, y: visible.minY) }
        return CGRect(origin: origin, size: size)
    }

    private func makeGrips() {
        for (index, frame) in region.gripFrames.enumerated() {
            let grip = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                               backing: .buffered, defer: false)
            grip.isReleasedWhenClosed = false
            grip.hidesOnDeactivate = false
            grip.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
            grip.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            grip.hasShadow = false
            grip.isOpaque = false
            grip.backgroundColor = .clear
            let view = LiveGripView(gesture: index == 4 ? .resize : .move)
            view.onDrag = { [weak self] in self?.drag($0, dx: $1, dy: $2) }
            view.onCommit = { [weak self] in self?.commitDrag() }
            grip.contentView = view
            grips.append(grip)
        }
    }

    private func drag(_ gesture: LiveRegion.Gesture, dx: CGFloat, dy: CGFloat) {
        let next = region.adjusted(gesture, dx: dx, dy: dy)
        guard next != (draftRegion ?? region) else { return }
        if draftRegion == nil {
            capture?.cancel()
            state.invalidateArea()
            translation?.cancel()
            translation = nil
            engine.cancel()
            result.string = ""
            status.stringValue = "영역 조정 중 · 놓으면 다시 읽어."
        }
        draftRegion = next
        outline.setFrame(next.desktopRect, display: true)
        for (grip, frame) in zip(grips, next.gripFrames) {
            grip.setFrame(frame, display: true)
        }
    }

    private func commitDrag() {
        guard let next = draftRegion else { return }
        draftRegion = nil
        region = next
        if panel.frame.intersects(next.desktopRect.insetBy(dx: -8, dy: -8)) {
            let content = Self.panelRect(beside: next.desktopRect, on: visibleFrame)
            let frame = panel.frameRect(forContentRect: content)
            panel.setFrame(panel.constrainFrameRect(frame, to: panel.screen), display: true)
        }
        status.stringValue = "새 영역을 읽는 중…"
        // Wait for the cancelled stream to stop before starting another. A second drag
        // cancels this pending restart too; only the final released region starts reading.
        startCapture(after: capture)
    }

    private func configureWindows() {
        for window in [outline, panel] {
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        }
        outline.ignoresMouseEvents = true
        outline.hasShadow = false
        outline.backgroundColor = .clear
        outline.isOpaque = false
        let border = NSView()
        border.wantsLayer = true
        border.layer?.borderColor = NSColor.systemTeal.cgColor
        border.layer?.borderWidth = 2
        outline.contentView = border

        panel.title = "한칸 · 실시간 번역 실험"
        panel.delegate = self
        result.isEditable = false
        result.font = .systemFont(ofSize: 15)
        result.textContainerInset = CGSize(width: 7, height: 7)
        result.isVerticallyResizable = true
        result.isHorizontallyResizable = false
        result.autoresizingMask = [.width]
        result.textContainer?.widthTracksTextView = true
        let scroll = NSScrollView()
        scroll.documentView = result
        scroll.hasVerticalScroller = true
        status.lineBreakMode = .byTruncatingTail
        let host = NSHostingView(rootView: AppleTranslationHost(engine: engine))
        let content = NSView()
        let stack = NSStackView(views: [status, scroll, host])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -6),
            status.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor),
            scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 100)
        ])
        panel.contentView = content
    }

    func start() {
        outline.orderFrontRegardless()
        panel.orderFrontRegardless()
        grips.forEach { $0.orderFrontRegardless() }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(interrupt), name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(interrupt), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(interrupt),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)

        startCapture()
    }

    private func startCapture(after previous: Task<Void, Never>? = nil) {
        capture = Task { [weak self, region, target] in
            if let previous { await previous.value }
            guard !Task.isCancelled else { return }
            let output = LiveFrameOutput()
            var activeStream: SCStream?
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                try Task.checkCancellation()
                guard let display = content.displays.first(where: { $0.displayID == region.displayID }),
                      content.applications.contains(where: { $0.processID == ProcessInfo.processInfo.processIdentifier })
                    else { throw CaptureError.noDisplay }
                let ownApp = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
                let filter = SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: [])
                let config = SCStreamConfiguration()
                config.sourceRect = region.sourceRect
                config.width = Int(region.pixelSize.width)
                config.height = Int(region.pixelSize.height)
                config.minimumFrameInterval = CMTime(value: 2, timescale: 5)
                config.queueDepth = 3
                config.showsCursor = false
                config.capturesAudio = false
                let stream = SCStream(filter: filter, configuration: config, delegate: output)
                try stream.addStreamOutput(output, type: .screen,
                    sampleHandlerQueue: DispatchQueue(label: "hankan.live.screen"))
                try await stream.startCapture()
                activeStream = stream
                try Task.checkCancellation()
                let context = CIContext()
                for try await pixels in output.frames {
                    try Task.checkCancellation()
                    let input = CIImage(cvPixelBuffer: pixels)
                    guard let frame = context.createCGImage(input, from: input.extent) else { continue }
                    // The buffer keeps one pending frame while Vision analyzes the current crop.
                    let analysis = try await OCRWorker.shared.analyzeOverlay(frame, targetLanguage: target)
                    try Task.checkCancellation()
                    self?.accept(analysis)
                }
            } catch is CancellationError { }
            catch {
                if !Task.isCancelled { self?.onStop?("실시간 캡처가 중지됐어. 화면 상태와 기록 권한을 확인해줘.") }
            }
            output.finish()
            if let activeStream { try? await activeStream.stopCapture() }
        }
    }

    private func accept(_ analysis: OverlayAnalysis) {
        guard let generation = state.observe(analysis.document.blocks.map(\.source)) else { return }
        translation?.cancel()
        engine.cancel()
        result.string = ""
        guard !analysis.paragraphs.isEmpty else {
            status.stringValue = analysis.document.blocks.isEmpty ? "영역 안에 글자가 없어." : "번역할 문단이 없어. 원문을 표시해."
            result.string = analysis.document.text
            return
        }
        status.stringValue = "바뀐 글을 번역하는 중…"
        translation = Task { [weak self, target] in
            guard let self else { return }
            var lines: [String] = []
            var fallback = false
            for paragraph in analysis.paragraphs {
                guard !Task.isCancelled, state.isCurrent(generation) else { return }
                if let cached = state.cached(paragraph) {
                    lines.append(cached)
                } else {
                    do {
                        let text = try await engine.translate(paragraph.source, from: paragraph.sourceLanguage, to: target)
                        guard !Task.isCancelled, state.isCurrent(generation) else { return }
                        state.remember(text, paragraph: paragraph, generation: generation)
                        lines.append(text)
                    } catch is CancellationError { return }
                    catch {
                        guard !Task.isCancelled, state.isCurrent(generation) else { return }
                        fallback = true
                        lines.append(paragraph.source)
                    }
                }
                result.string = lines.joined(separator: "\n\n")
            }
            status.stringValue = fallback ? "일부 원문 표시 · 필요하면 영역 번역에서 언어 팩 준비" : "실시간 번역 중 · 닫으면 중지"
        }
    }

    @objc private func interrupt(_ note: Notification) {
        onStop?("디스플레이 상태가 바뀌어 실시간 번역을 중지했어.")
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool { onStop?(nil); return false }

    func stop() {
        state.stop()
        capture?.cancel()
        capture = nil
        translation?.cancel()
        translation = nil
        engine.cancel()
        panel.orderOut(nil)
        outline.orderOut(nil)
        grips.forEach { $0.orderOut(nil) }
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }
}
