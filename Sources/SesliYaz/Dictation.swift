import AppKit
import AVFoundation
import Carbon.HIToolbox

/// Mikrofon → yazı → odaktaki alan akışını yönetir.
@MainActor
final class Dictation {
    private enum State { case idle, starting, recording, finishing }

    var language = "tr-TR"
    var onActiveChange: (Bool) -> Void = { _ in }
    var isActive: Bool { state != .idle }

    private let hud: HUD
    private var state = State.idle { didSet { onActiveChange(isActive) } }
    private var stopRequested = false
    private var engine: AVAudioEngine?
    private var transcriber: Transcriber?
    private var targetPID: pid_t?
    private var lastInserted: Character?
    private var inserted = false
    private var undelivered = ""
    private var configObserver: NSObjectProtocol?

    init(hud: HUD) {
        self.hud = hud
        hud.model.onStop = { [weak self] in self?.stop() }
        // Başka uygulamaya geçilince yazı yanlış yere gitmesin.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isActive, self.frontmostPID != self.targetPID else { return }
                self.stop()
            }
        }
    }

    private var frontmostPID: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }

    func toggle() { isActive ? stop() : start() }

    func start() {
        guard state == .idle else { return }
        guard !IsSecureEventInputEnabled() else {
            return hud.show("Parola alanlarında dikte kapalıdır", recording: false, hideAfter: 3)
        }
        state = .starting
        stopRequested = false
        targetPID = frontmostPID
        inserted = false
        undelivered = ""
        hud.show("Hazırlanıyor…", recording: true)
        Task { await session() }
    }

    func stop() {
        switch state {
        case .starting:
            stopRequested = true
        case .recording:
            state = .finishing
            stopAudio()
            transcriber?.endAudio()
        case .idle, .finishing:
            break
        }
    }

    private func session() async {
        do {
            guard await AVCaptureDevice.requestAccess(for: .audio) else {
                finish("Mikrofon izni gerekli: Sistem Ayarları → Gizlilik ve Güvenlik → Mikrofon")
                return
            }
            try await Transcriber.prepare(language: language) { [hud] in
                Task { @MainActor in hud.show("Dil modeli indiriliyor (yalnızca ilk sefer)…", recording: true) }
            }
            let transcriber = try await Transcriber(language: language)
            guard !stopRequested else { return finish(nil) }
            self.transcriber = transcriber
            try startAudio(feeding: transcriber)
            state = .recording
            hud.show("Dinliyorum…", recording: true)
            try await transcriber.run { [weak self] text, isFinal in
                self?.handle(text, isFinal: isFinal)
            }
            if undelivered.isEmpty {
                finish(nil)
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(undelivered, forType: .string)
                finish("Uygulama değişti; kalan metin panoya kopyalandı")
            }
        } catch {
            finish("Hata: \(error.localizedDescription)")
        }
    }

    private func finish(_ message: String?) {
        stopAudio()
        transcriber?.endAudio()
        transcriber = nil
        state = .idle
        if let message { hud.show(message, recording: false, hideAfter: 5) } else { hud.hide() }
    }

    private func handle(_ text: String, isFinal: Bool) {
        guard isFinal else {
            if !text.isEmpty { hud.show(text, recording: true) }
            return
        }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        guard frontmostPID == targetPID, !IsSecureEventInputEnabled() else {
            undelivered += (undelivered.isEmpty ? "" : " ") + clean
            return
        }
        let previous = inserted ? lastInserted : FocusedField.current()?.characterBeforeCaret
        TextInserter.insert(Self.needsSpace(after: previous, before: clean) ? " " + clean : clean)
        inserted = true
        lastInserted = clean.last
        hud.show(clean, recording: true)
    }

    static func needsSpace(after previous: Character?, before text: String) -> Bool {
        guard let previous, let first = text.first else { return false }
        return !previous.isWhitespace && !"([{\"'“‘/".contains(previous) && !".,;:!?…)]}".contains(first)
    }

    private func startAudio(feeding transcriber: Transcriber) throws {
        let engine = AVAudioEngine()
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw TranscriberError.noMicrophone }
        let model = hud.model
        engine.inputNode.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            transcriber.feed(buffer)
            let level = Self.level(of: buffer)
            DispatchQueue.main.async { model.level = level }
        }
        self.engine = engine
        engine.prepare()
        try engine.start()
        // Mikrofon değişirse (ör. AirPods takılırsa) motor durur; oturumu düzgün kapat.
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.engine?.isRunning == false else { return }
                self.stop()
            }
        }
    }

    private func stopAudio() {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }

    nonisolated private static func level(of buffer: AVAudioPCMBuffer) -> CGFloat {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
        return CGFloat(min(1, (sum / Float(buffer.frameLength)).squareRoot() * 10))
    }
}
