import AppKit
import AVFoundation

// Geliştirme için: SesliYaz --transcribe dosya.aiff [dil]
if CommandLine.arguments.count > 2, CommandLine.arguments[1] == "--transcribe" {
    let language = CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : "tr-TR"
    let file = try AVAudioFile(forReading: URL(fileURLWithPath: CommandLine.arguments[2]))
    try await Transcriber.prepare(language: language) { print("model indiriliyor") }
    let transcriber = try await Transcriber(language: language)
    let format = file.processingFormat
    while file.framePosition < file.length {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2048) else { break }
        try file.read(into: buffer)
        transcriber.feed(buffer)
    }
    transcriber.endAudio()
    try await transcriber.run { text, isFinal in print(isFinal ? "KESİN" : "taslak", "[\(text)]") }
    exit(0)
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
