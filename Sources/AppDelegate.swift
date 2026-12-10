import AppKit
import ImageIO

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private var statusItem: NSStatusItem!
    private var overlayWindows: [NSWindow] = []
    private var job: Task<Void, Never>?
    private var runID = UUID()
    private let original = NSTextView()
    private let translated = NSTextView()
    private let preview = NSImageView()
    private let status = NSTextField(labelWithString: "영역 번역을 누르고 읽고 싶은 부분을 드래그해줘.")
    private let progress = NSProgressIndicator()
    private var captureButton: NSButton!
    private var fileButton: NSButton!
    private var retryButton: NSButton!
    private var copyButton: NSButton!
    private var cancelButton: NSButton!
    private var globalHotKey: GlobalHotKey?
    private var live: LiveTranslation?
    private var currentAnalysis: OverlayAnalysis?
    private var currentResults: TranslationResults?
    private var currentSettings = TranslationSettings.load()
    private var preparingLanguages = false
    private var resumeOverlayOnActivation = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        if NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return }
        buildMenu()
        buildWindow()
        if !CommandLine.arguments.contains("--no-global-hotkey") {
            registerGlobalHotKey()
        }
        showWindow()
        if let index = CommandLine.arguments.firstIndex(of: "--open-image"), CommandLine.arguments.count > index + 1 {
            openImage(URL(fileURLWithPath: CommandLine.arguments[index + 1]))
        }
        if let index = CommandLine.arguments.firstIndex(of: "--preview-overlay"), CommandLine.arguments.count > index + 1,
           let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[index + 1]) as CFURL, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            previewOverlay(image)
        }
    }

    private func registerGlobalHotKey() {
        let hotKey = GlobalHotKey { [weak self] in self?.beginCapture() }
        let result = hotKey.register()
        if result == 0 {
            globalHotKey = hotKey
            captureButton.toolTip = "전역 단축키: " + GlobalHotKey.displayName
            statusItem.menu?.items.first?.title = "영역 번역…  " + GlobalHotKey.displayName
        } else {
            status.stringValue = GlobalHotKey.displayName + " 전역 단축키를 등록하지 못했어. 메뉴 막대의 영역 번역은 계속 쓸 수 있어."
            captureButton.toolTip = status.stringValue
            NSLog("Hankan: global shortcut registration failed (%d)", result)
        }
    }

    private func button(_ title: String, action: Selector) -> NSButton {
        let control = NSButton(title: title, target: self, action: action)
        control.bezelStyle = .rounded
        control.controlSize = .large
        return control
    }

    private func buildMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem()
        menu.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu
        appMenu.addItem(withTitle: "한칸 종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let taskMenuItem = NSMenuItem(title: "번역", action: nil, keyEquivalent: "")
        let taskMenu = NSMenu(title: "번역")
        let capture = NSMenuItem(title: "영역 번역…", action: #selector(beginCapture), keyEquivalent: "t")
        capture.keyEquivalentModifierMask = [.command, .shift]
        capture.target = self
        taskMenu.addItem(capture)
        let show = NSMenuItem(title: "결과 창 열기", action: #selector(showWindow), keyEquivalent: "0")
        show.target = self
        taskMenu.addItem(show)
        taskMenuItem.submenu = taskMenu
        menu.addItem(taskMenuItem)
        let editItem = NSMenuItem(title: "편집", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "편집")
        for (name, selector, key) in [("잘라내기", #selector(NSText.cut(_:)), "x"), ("복사", #selector(NSText.copy(_:)), "c"), ("붙여넣기", #selector(NSText.paste(_:)), "v"), ("전체 선택", #selector(NSText.selectAll(_:)), "a")] {
            editMenu.addItem(withTitle: name, action: selector, keyEquivalent: key)
        }
        editItem.submenu = editMenu
        menu.addItem(editItem)
        NSApp.mainMenu = menu

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "한칸")
        let trayMenu = NSMenu()
        for (name, action) in [("영역 번역…", #selector(beginCapture)),
                               ("실시간 영역 번역 (실험)…", #selector(beginLiveCapture)),
                               ("실시간 번역 중지", #selector(stopLive)),
                               ("결과 창 열기", #selector(showWindow))] {
            let item = NSMenuItem(title: name, action: action, keyEquivalent: "")
            item.target = self
            trayMenu.addItem(item)
        }
        trayMenu.addItem(.separator())
        trayMenu.addItem(withTitle: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        statusItem.menu = trayMenu
    }

    private func textPane(title: String, detail: String, textView: NSTextView, editable: Bool) -> NSView {
        let heading = NSTextField(labelWithString: title)
        heading.font = .systemFont(ofSize: 18, weight: .semibold)
        let subtitle = NSTextField(labelWithString: detail)
        subtitle.font = .systemFont(ofSize: 11)
        subtitle.textColor = .secondaryLabelColor
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = true
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 12
        textView.isEditable = editable
        textView.isSelectable = true
        textView.isRichText = false
        textView.font = .systemFont(ofSize: 16)
        textView.textColor = .labelColor
        textView.backgroundColor = .textBackgroundColor
        textView.textContainerInset = NSSize(width: 14, height: 14)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        scroll.documentView = textView
        let stack = NSStackView(views: [heading, subtitle, scroll])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        scroll.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([scroll.widthAnchor.constraint(equalTo: stack.widthAnchor), scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 240)])
        return stack
    }

    private func buildWindow() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 760),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "한칸"
        window.minSize = NSSize(width: 800, height: 640)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        let root = NSView()
        window.contentView = root
        let targetName = TranslationSettings.load().targetLanguage.displayName
        let title = NSTextField(labelWithString: "화면 속 글자를 \(targetName)로")
        title.font = .systemFont(ofSize: 25, weight: .bold)
        let subtitle = NSTextField(labelWithString: "문단별 자동 감지 → \(targetName) · Space 원문 전환 · Esc 닫기")
        subtitle.font = .systemFont(ofSize: 13)
        subtitle.textColor = .secondaryLabelColor
        captureButton = button("영역 번역", action: #selector(beginCapture))
        captureButton.contentTintColor = .systemTeal
        fileButton = button("이미지 열기…", action: #selector(chooseImage))
        retryButton = button("로컬 AI 재번역", action: #selector(retranslate))
        copyButton = button("번역 복사", action: #selector(copyTranslation))
        cancelButton = button("중지", action: #selector(cancelWork))
        cancelButton.isHidden = true
        retryButton.isEnabled = false
        copyButton.isEnabled = false
        let toolbar = NSStackView(views: [captureButton, fileButton, retryButton, copyButton, cancelButton])
        toolbar.spacing = 8
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.wantsLayer = true
        preview.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.05).cgColor
        preview.layer?.cornerRadius = 12
        preview.toolTip = "선택한 화면 조각"
        preview.translatesAutoresizingMaskIntoConstraints = false
        preview.heightAnchor.constraint(equalToConstant: 155).isActive = true
        let panes = NSStackView(views: [textPane(title: "인식한 원문", detail: "전체 원문을 복사하거나 고친 뒤 로컬 AI로 다시 번역할 수 있어.", textView: original, editable: true),
                                        textPane(title: "\(targetName) 번역", detail: "이 Mac에서 번역한 결과", textView: translated, editable: false)])
        panes.orientation = .horizontal
        panes.distribution = .fillEqually
        panes.alignment = .top
        panes.spacing = 18
        for pane in panes.arrangedSubviews { pane.heightAnchor.constraint(equalTo: panes.heightAnchor).isActive = true }
        progress.style = .spinning
        progress.controlSize = .small
        progress.isDisplayedWhenStopped = false
        status.font = .systemFont(ofSize: 12)
        status.textColor = .secondaryLabelColor
        status.lineBreakMode = .byWordWrapping
        status.maximumNumberOfLines = 3
        let footer = NSStackView(views: [progress, status])
        footer.spacing = 8
        let stack = NSStackView(views: [title, subtitle, toolbar, preview, panes, footer])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),
            preview.widthAnchor.constraint(equalTo: stack.widthAnchor),
            panes.widthAnchor.constraint(equalTo: stack.widthAnchor),
            footer.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
    }

    @objc func showWindow() {
        stopLive()
        if !overlayWindows.isEmpty {
            runID = UUID()
            job?.cancel()
            clearOverlays()
            busy(false, message: "인식한 원문과 번역을 확인할 수 있어.")
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func busy(_ active: Bool, message: String) {
        captureButton.isEnabled = !active
        fileButton.isEnabled = !active
        retryButton.isEnabled = !active && !original.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        original.isEditable = !active && overlayWindows.isEmpty
        copyButton.isEnabled = !active && !translated.string.isEmpty
        cancelButton.isHidden = !active
        active ? progress.startAnimation(nil) : progress.stopAnimation(nil)
        status.stringValue = message
    }

    private func clearOverlays() {
        preparingLanguages = false
        resumeOverlayOnActivation = false
        for overlay in overlayWindows {
            (overlay.contentView as? OverlayResultView)?.dispose()
            overlay.orderOut(nil)
        }
        overlayWindows.removeAll()
    }
    private func finishOverlay() {
        runID = UUID()
        job?.cancel()
        job = nil
        clearOverlays()
        busy(false, message: "화면 번역을 닫았어. 메뉴 막대에서 다시 시작할 수 있어.")
        window.orderOut(nil)
        NSApp.hide(nil)
    }
    @objc func cancelWork() {
        runID = UUID()
        job?.cancel()
        job = nil
        clearOverlays()
        busy(false, message: "취소했어. 다시 영역을 선택할 수 있어.")
        showWindow()
    }
    @objc func beginCapture() { selectRegion(liveMode: false) }
    @objc private func beginLiveCapture() { selectRegion(liveMode: true) }

    @objc private func stopLive() { endLive(message: nil) }

    private func endLive(message: String?) {
        guard let live else { return }
        self.live = nil
        live.stop()
        busy(false, message: message ?? "실시간 번역을 중지했어.")
    }

    private func startLive(selection: NSRect, display: FrozenDisplay) {
        job?.cancel()
        job = nil
        runID = UUID()
        clearOverlays()
        let region = LiveRegion(displayID: display.displayID, displayFrame: display.screen.frame,
                                selection: selection, pixelScale: display.screen.backingScaleFactor)
        let session = LiveTranslation(region: region, screen: display.screen,
                                      target: TranslationSettings.load().targetLanguage)
        live = session
        session.onStop = { [weak self] message in self?.endLive(message: message) }
        busy(false, message: "실시간 번역은 메뉴 막대나 번역 창에서 중지할 수 있어.")
        session.start()
    }

    private func selectRegion(liveMode: Bool) {
        stopLive()
        runID = UUID()
        let id = runID
        job?.cancel()
        clearOverlays()
        busy(true, message: "화면을 준비하고 있어…")
        window.orderOut(nil)
        job = Task { [self] in
            do {
                try await Task.sleep(nanoseconds: 180_000_000)
                let displays = try await ScreenCapture.freeze()
                try Task.checkCancellation()
                guard runID == id else { return }
                if NSApp.isHidden { NSApp.unhideWithoutActivation() }
                for display in displays {
                    let view = SelectionView(image: display.image, frame: NSRect(origin: .zero, size: display.screen.frame.size))
                    let overlay = SelectionWindow(contentRect: display.screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                    overlay.level = .screenSaver
                    overlay.isOpaque = true
                    overlay.backgroundColor = .black
                    overlay.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
                    overlay.contentView = view
                    overlay.acceptsMouseMovedEvents = true
                    view.onSelect = { [weak self, weak overlay] image, selection in
                        guard let self = self, let overlay = overlay else { return }
                        if liveMode { self.startLive(selection: selection, display: display) }
                        else {
                            self.startOverlay(selectedImage: image, frozenImage: display.image,
                                              selection: selection, in: overlay)
                        }
                    }
                    view.onCancel = { [weak self] in self?.finishOverlay() }
                    overlayWindows.append(overlay)
                    overlay.makeKeyAndOrderFront(nil)
                    overlay.makeFirstResponder(view)
                }
                NSApp.activate(ignoringOtherApps: true)
            } catch is CancellationError { }
            catch {
                guard runID == id else { return }
                showError(error)
            }
        }
    }

    private func startOverlay(selectedImage: CGImage, frozenImage: CGImage, selection: NSRect, in overlay: NSWindow) {
        job?.cancel()
        runID = UUID()
        let id = runID
        // One snapshot keeps model and language choices consistent throughout this capture.
        let settings = TranslationSettings.load()
        for other in overlayWindows where other !== overlay {
            (other.contentView as? OverlayResultView)?.dispose()
            other.orderOut(nil)
        }
        overlayWindows = [overlay]
        let view = OverlayResultView(frozenImage: frozenImage, selectedImage: selectedImage,
                                     selection: selection, frame: NSRect(origin: .zero, size: overlay.frame.size),
                                     targetLanguage: settings.targetLanguage)
        view.onClose = { [weak self] in self?.finishOverlay() }
        overlay.contentView = view
        overlay.makeKeyAndOrderFront(nil)
        overlay.makeFirstResponder(view)
        preview.image = NSImage(cgImage: selectedImage, size: NSSize(width: selectedImage.width, height: selectedImage.height))
        original.string = ""
        translated.string = ""
        busy(true, message: "화면 위에 번역하고 있어…")
        currentAnalysis = nil
        currentResults = nil
        currentSettings = settings
        view.onLocalAI = { [weak self] in self?.retranslate() }
        view.appleEngine.onPreparationChanged = { [weak self, weak overlay] preparing in
            guard let self, self.runID == id else { return }
            self.preparingLanguages = preparing
            // System language sheets must not be obscured by a screenSaver-level window.
            overlay?.level = preparing ? .normal : .screenSaver
            if !preparing && !NSApp.isActive {
                overlay?.orderOut(nil)
                self.resumeOverlayOnActivation = true
            }
        }
        job = Task {
            do {
                let analysis = try await OCRWorker.shared.analyzeOverlay(selectedImage, targetLanguage: settings.targetLanguage)
                try Task.checkCancellation()
                guard runID == id else { return }
                currentAnalysis = analysis
                currentResults = TranslationResults(document: analysis.document, translatedBlockIDs: Set(analysis.paragraphs.map(\.id)))
                original.string = analysis.document.text
                view.setSource(analysis.document.text)
                guard !analysis.paragraphs.isEmpty else {
                    view.setStatus("번역할 문단이 없어. 인식한 원문은 복사할 수 있어 · Esc 닫기")
                    busy(false, message: "같은 언어·판별이 불확실한 글은 원문을 유지해.")
                    return
                }
                await translateAnalysis(analysis, engine: view.appleEngine, localAI: false, view: view, run: id)
            } catch is CancellationError { }
            catch {
                guard runID == id else { return }
                view.setStatus("글자를 읽지 못했어 · Esc 닫기")
                busy(false, message: "영역을 조정해서 다시 시도해줘.")
            }
        }
    }

    private func translateAnalysis(_ analysis: OverlayAnalysis, engine: any TranslationEngine,
                                   localAI: Bool, view: OverlayResultView?, run: UUID) async {
        guard let version = currentResults?.begin() else { return }
        var failures = 0
        var lastFailure = ""
        view?.setLocalAIEnabled(false)
        for paragraph in analysis.paragraphs {
            do {
                try Task.checkCancellation()
                let text = try await engine.translate(paragraph.source, from: paragraph.sourceLanguage,
                                                      to: currentSettings.targetLanguage)
                try Task.checkCancellation()
                guard runID == run else { return }
                guard currentResults?.accept(text, blockID: paragraph.id, version: version, localAI: localAI) == true else { return }
                let values = analysis.paragraphs.compactMap { paragraph -> OverlayTranslation? in
                    guard let text = currentResults?.text(for: paragraph.id) else { return nil }
                    return OverlayTranslation(paragraph: paragraph, text: text)
                }
                view?.setTranslations(values)
                translated.string = values.map(\.text).joined(separator: "\n\n")
            } catch is CancellationError {
                guard runID == run else { return }
                busy(false, message: "번역을 중지했어. 원문과 완료된 결과는 유지해.")
                view?.setStatus(status.stringValue)
                view?.setLocalAIEnabled(true)
                return
            } catch {
                guard runID == run else { return }
                failures += 1
                // Only known app errors have user-facing messages; never surface response bodies.
                lastFailure = (error as? AppleEngineError)?.errorDescription ?? "로컬 번역을 완료하지 못했어. 연결과 TranslateGemma 모델 설정을 확인해줘."
                if let appleError = error as? AppleEngineError {
                    switch appleError {
                    case .declined, .preparationFailed: break
                    default: continue
                    }
                    break
                }
            }
        }
        guard runID == run else { return }
        let message = failures == 0 ? "번역 완료 · 원문 복사 가능 · Esc 닫기" : lastFailure + " 완료된 결과는 유지해."
        busy(false, message: message)
        view?.setStatus(message)
        view?.setLocalAIEnabled(true)
    }

    private func previewOverlay(_ image: CGImage) {
        guard let screen = NSScreen.main else { return }
        window.orderOut(nil)
        let size = NSSize(width: image.width, height: image.height)
        let scale = min(1, min((screen.visibleFrame.width - 80) / size.width, (screen.visibleFrame.height - 100) / size.height))
        let frame = NSRect(x: screen.visibleFrame.midX - size.width * scale / 2,
                           y: screen.visibleFrame.midY - size.height * scale / 2,
                           width: size.width * scale, height: size.height * scale)
        let overlay = SelectionWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        overlay.level = .screenSaver
        overlay.isOpaque = true
        overlay.backgroundColor = .black
        startOverlay(selectedImage: image, frozenImage: image,
                     selection: NSRect(origin: .zero, size: frame.size), in: overlay)
    }

    private func showError(_ error: Error) {
        clearOverlays()
        showWindow()
        busy(false, message: error.localizedDescription)
        let alert = NSAlert()
        alert.messageText = "번역을 시작하지 못했어"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "확인")
        if error is CaptureError {
            alert.addButton(withTitle: "화면 기록 설정 열기")
        }
        alert.beginSheetModal(for: window) { response in
            if response == .alertSecondButtonReturn,
               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    @objc func chooseImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .heic]
        panel.allowsMultipleSelection = false
        panel.beginSheetModal(for: window) { [weak self] response in
            if response == .OK, let url = panel.url { self?.openImage(url) }
        }
    }
    private func openImage(_ url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            busy(false, message: "이미지를 읽지 못했어. PNG 또는 JPEG 파일로 시도해줘.")
            return
        }
        previewOverlay(image)
    }
    @objc func retranslate() {
        guard var analysis = currentAnalysis else { return }
        if original.string != analysis.document.text {
            analysis = OverlayLayout.editedText(original.string, targetLanguage: currentSettings.targetLanguage)
            currentAnalysis = analysis
            currentResults = TranslationResults(document: analysis.document, translatedBlockIDs: Set(analysis.paragraphs.map(\.id)))
            // Results for the previous source must not be presented as translations of the edit.
            translated.string = ""
        }
        guard !analysis.paragraphs.isEmpty else {
            busy(false, message: "번역 대상이 없어. 수정한 원문은 복사할 수 있어.")
            return
        }
        job?.cancel()
        runID = UUID()
        let id = runID
        preparingLanguages = false
        let view = overlayWindows.first?.contentView as? OverlayResultView
        view?.appleEngine.cancel()
        busy(true, message: "로컬 AI로 다시 번역 중… 기본 결과는 유지해.")
        let engine = OMLXTranslationEngine(settings: currentSettings)
        job = Task {
            await translateAnalysis(analysis, engine: engine, localAI: true, view: view, run: id)
        }
    }
    @objc func copyTranslation() {
        guard !translated.string.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(translated.string, forType: .string)
        status.stringValue = "번역을 복사했어."
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard window != nil else { return false }
        showWindow()
        return true
    }
    func applicationDidResignActive(_ notification: Notification) {
        // A frozen window must not remain over another app after Cmd-Tab or a click on a second display.
        if !overlayWindows.isEmpty {
            if preparingLanguages {
                // Keep the mounted SwiftUI host alive; remove the frozen screen from view.
                overlayWindows.forEach { $0.orderOut(nil) }
                resumeOverlayOnActivation = true
            } else { finishOverlay() }
        }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        guard resumeOverlayOnActivation else { return }
        resumeOverlayOnActivation = false
        overlayWindows.first?.makeKeyAndOrderFront(nil)
    }
    func applicationWillTerminate(_ notification: Notification) {
        stopLive()
        globalHotKey?.unregister()
        job?.cancel()
        clearOverlays()
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        runID = UUID()
        job?.cancel()
        clearOverlays()
        busy(false, message: "메뉴 막대에서 다시 영역 번역을 시작할 수 있어.")
        return true
    }
}
