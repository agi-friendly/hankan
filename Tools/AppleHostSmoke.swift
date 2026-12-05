import AppKit
import SwiftUI
import Translation

// Explicit synthetic smoke test. Never downloads packs or registers a hotkey.
@MainActor
final class SmokeDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    var engine: AppleTranslationEngine?
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task {
            let availability = await LanguageAvailability().status(from: Locale.Language(identifier: "en"),
                                                                   to: Locale.Language(identifier: "ko"))
            guard availability == .installed else {
                print("SKIP: English/Korean packs are not installed; no download requested.")
                exit(0)
            }
            let engine = AppleTranslationEngine(availability: { _, _ in .installed })
            self.engine = engine
            let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 640, height: 120),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            self.window = window
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: AppleTranslationHost(engine: engine))
            window.orderFront(nil) // Never key, never activate the application.
            DispatchQueue.main.asyncAfter(deadline: .now() + 40) {
                engine.cancel()
                print("FAIL: Apple host did not complete within 40 seconds.")
                exit(1)
            }
            do {
                for _ in 0..<2 {
                    let result = try await engine.translate("This is a synthetic translation test.", from: .english, to: .korean)
                    guard result.unicodeScalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) }) else {
                        print("FAIL: Apple result did not contain Korean text.")
                        exit(1)
                    }
                }
                print("PASS: two installed-language translations through the mounted SwiftUI host. Content not logged.")
                window.orderOut(nil)
                engine.cancel()
                exit(0)
            } catch {
                print("FAIL: Apple host translation failed. Content and framework error payload not logged.")
                exit(1)
            }
        }
    }
}

@main
struct SmokeMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = SmokeDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
