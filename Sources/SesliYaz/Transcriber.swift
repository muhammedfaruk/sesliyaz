import AVFoundation
import Speech

enum TranscriberError: LocalizedError {
    case unsupportedLanguage, noAudioFormat, noMicrophone

    var errorDescription: String? {
        switch self {
        case .unsupportedLanguage: return "Bu dil desteklenmiyor"
        case .noAudioFormat: return "Uygun ses biçimi bulunamadı"
        case .noMicrophone: return "Mikrofon bulunamadı"
        }
    }
}

/// Tek bir dikte oturumu. Ses cihaz üzerinde çözülür, dışarı gönderilmez.
final class Transcriber {
    private let module: DictationTranscriber
    private let analyzer: SpeechAnalyzer
    private let format: AVAudioFormat
    private let input: AsyncStream<AnalyzerInput>
    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private var converter: AVAudioConverter?
    private var pause = PauseDetector()

    /// Dil modeli kurulu değilse indirir (yalnızca ilk kullanımda).
    static func prepare(language: String, onDownload: @escaping () -> Void = {}) async throws {
        let module = try await makeModule(language)
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            onDownload()
            try await request.downloadAndInstall()
        }
    }

    private static func makeModule(_ language: String) async throws -> DictationTranscriber {
        guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: Locale(identifier: language)) else {
            throw TranscriberError.unsupportedLanguage
        }
        return DictationTranscriber(
            locale: locale,
            contentHints: [],
            transcriptionOptions: [.punctuation],
            reportingOptions: [.volatileResults, .frequentFinalization],
            attributeOptions: [])
    }

    init(language: String) async throws {
        module = try await Self.makeModule(language)
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]) else {
            throw TranscriberError.noAudioFormat
        }
        self.format = format
        analyzer = SpeechAnalyzer(modules: [module])
        (input, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
    }

    /// Ses iş parçacığından çağrılır.
    func feed(_ buffer: AVAudioPCMBuffer) {
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none
        }
        guard let converter else { return }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
        var used = false
        converter.convert(to: out, error: nil) { _, status in
            if used { status.pointee = .noDataNow; return nil }
            used = true
            status.pointee = .haveData
            return buffer
        }
        if out.frameLength > 0 { continuation.yield(AnalyzerInput(buffer: out)) }

        // Motor kendi başına ~2 sn bekliyor; konuşma durunca metni hemen kesinleştir.
        if pause.speechEnded(in: buffer) {
            Task { [analyzer] in try? await analyzer.finalize(through: nil) }
        }
    }

    func endAudio() { continuation.finish() }

    /// `endAudio` çağrılıp son sonuçlar gelene kadar sürer.
    func run(onResult: @escaping @MainActor (_ text: String, _ isFinal: Bool) -> Void) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { [module] in
                for try await result in module.results {
                    await onResult(String(result.text.characters), result.isFinal)
                }
            }
            group.addTask { [analyzer, input] in
                if let last = try await analyzer.analyzeSequence(input) {
                    try await analyzer.finalizeAndFinish(through: last)
                } else {
                    await analyzer.cancelAndFinishNow()
                }
            }
            try await group.waitForAll()
        }
    }
}

/// Konuşmanın ardından gelen kısa sessizliği, ortam gürültüsüne uyum sağlayarak yakalar.
struct PauseDetector {
    private let pauseLength = 0.5
    private var noiseFloor: Float = 0.01
    private var speaking = false
    private var silence = 0.0

    /// Her konuşma parçasının sonunda bir kez true döner.
    mutating func speechEnded(in buffer: AVAudioPCMBuffer) -> Bool {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return false }
        var sum: Float = 0
        for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
        let level = (sum / Float(buffer.frameLength)).squareRoot()
        let duration = Double(buffer.frameLength) / buffer.format.sampleRate

        // Taban sessizliğe hemen iner, gürültü artarsa yavaşça (~%5/sn) yükselir.
        noiseFloor = min(level, noiseFloor * Float(1 + 0.05 * duration))
        noiseFloor = max(noiseFloor, 0.0005)

        if level > max(0.003, noiseFloor * 3) {
            speaking = true
            silence = 0
            return false
        }
        silence += duration
        guard speaking, silence >= pauseLength else { return false }
        speaking = false
        return true
    }
}
