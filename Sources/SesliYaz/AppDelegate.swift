import AppKit
import ApplicationServices
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let defaults = UserDefaults.standard
    private let hud = HUD()
    private lazy var dictation = Dictation(hud: hud)
    private lazy var hotkey = Hotkey(choice: HotkeyChoice(rawValue: defaults.string(forKey: "hotkey") ?? "") ?? .rightCommand)
    private let micButton = MicButton()
    private var statusItem: NSStatusItem!
    private var clickMonitor: Any?
    private let languages = [("Türkçe", "tr-TR"), ("English", "en-US")]

    private var showsMicButton: Bool { defaults.bool(forKey: "micButton") }

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["micButton": true, "language": "tr-TR"])
        dictation.language = defaults.string(forKey: "language") ?? "tr-TR"

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        setIcon(active: false)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        dictation.onActiveChange = { [weak self] active in
            self?.setIcon(active: active)
            if active { self?.micButton.hide() }
        }
        hotkey.onTap = { [weak self] in self?.dictation.toggle() }
        hotkey.onHoldStart = { [weak self] in self?.dictation.start() }
        hotkey.onHoldEnd = { [weak self] in self?.dictation.stop() }
        micButton.onClick = { [weak self] in self?.dictation.start() }

        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if AXIsProcessTrustedWithOptions(options) { activate() } else { waitForPermission() }
    }

    private func waitForPermission() {
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
            guard AXIsProcessTrusted() else { return }
            timer.invalidate()
            MainActor.assumeIsolated { self?.activate() }
        }
    }

    private func activate() {
        hotkey.start()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp, .keyDown]) { [weak self] event in
            let clicked = event.type == .leftMouseUp
            MainActor.assumeIsolated { clicked ? self?.fieldClicked() : self?.micButton.hide() }
        }
        hud.show("SesliYaz hazır. Yazı alanına tıklayıp \(hotkey.choice.title) tuşuna basın.", recording: false, hideAfter: 5)
    }

    private func fieldClicked() {
        guard showsMicButton, !dictation.isActive else { return }
        // Tıklanan uygulamanın odağı güncellemesine zaman tanı.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            guard let self, !self.dictation.isActive else { return }
            if let field = FocusedField.current(), let mouse = CGEvent(source: nil)?.location,
               field.frame.contains(mouse) {
                self.micButton.show(for: field)
            } else {
                self.micButton.hide()
            }
        }
    }

    private func setIcon(active: Bool) {
        let image = NSImage(systemSymbolName: active ? "mic.fill" : "mic", accessibilityDescription: "SesliYaz")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.contentTintColor = active ? .systemRed : nil
    }

    // MARK: Menü

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            add(to: menu, "⚠️ Erişilebilirlik izni ver…", #selector(openAccessibility))
            menu.addItem(.separator())
        }
        add(to: menu, dictation.isActive ? "Dikteyi durdur" : "Dikteyi başlat", #selector(toggleDictation))
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Dil"))
        for (title, id) in languages {
            add(to: menu, title, #selector(pickLanguage), value: id, on: dictation.language == id)
        }
        menu.addItem(.sectionHeader(title: "Kısayol (dokun: aç/kapat, basılı tut: bas-konuş)"))
        for choice in HotkeyChoice.allCases {
            add(to: menu, choice.title, #selector(pickHotkey), value: choice.rawValue, on: hotkey.choice == choice)
        }
        menu.addItem(.separator())
        add(to: menu, "Yazı alanında mikrofon düğmesi göster", #selector(toggleMicButton), on: showsMicButton)
        add(to: menu, "Oturum açılınca başlat", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Çık", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
    }

    private func add(to menu: NSMenu, _ title: String, _ action: Selector, value: String? = nil, on: Bool = false) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = value
        item.state = on ? .on : .off
        menu.addItem(item)
    }

    @objc private func toggleDictation() { dictation.toggle() }

    @objc private func pickLanguage(_ item: NSMenuItem) {
        guard let id = item.representedObject as? String else { return }
        dictation.language = id
        defaults.set(id, forKey: "language")
    }

    @objc private func pickHotkey(_ item: NSMenuItem) {
        guard let choice = (item.representedObject as? String).flatMap(HotkeyChoice.init) else { return }
        hotkey.choice = choice
        defaults.set(choice.rawValue, forKey: "hotkey")
    }

    @objc private func toggleMicButton() {
        defaults.set(!showsMicButton, forKey: "micButton")
        micButton.hide()
    }

    @objc private func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            hud.show("Hata: \(error.localizedDescription)", recording: false, hideAfter: 5)
        }
    }

    @objc private func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}
