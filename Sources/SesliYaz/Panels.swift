import AppKit
import SwiftUI

/// Odağı çalmayan yüzen pencere; yazı alanı etkin kalır.
final class FloatingPanel: NSPanel {
    init(size: CGSize, content: some View) {
        super.init(contentRect: CGRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        let host = ClickThroughHost(rootView: AnyView(content))
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { false }
}

/// Pencere etkin değilken de ilk tıklamayı kabul eder.
private final class ClickThroughHost: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class HUDModel: ObservableObject {
    @Published var text = ""
    @Published var level: CGFloat = 0
    @Published var recording = false
    var onStop: () -> Void = {}
}

struct HUDView: View {
    @ObservedObject var model: HUDModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: model.recording ? "mic.fill" : "info.circle")
                .foregroundStyle(model.recording ? .red : .secondary)
                .scaleEffect(1 + model.level * 0.5)
                .animation(.easeOut(duration: 0.1), value: model.level)
                .frame(width: 24)
            Text(model.text)
                .lineLimit(2)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .leading)
            if model.recording {
                Button(action: model.onStop) { Image(systemName: "stop.circle.fill").font(.title2) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dikteyi durdur")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator))
        .padding(8)
    }
}

struct MicButtonView: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "mic.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color.accentColor, in: Circle())
        }
        .buttonStyle(.plain)
        .shadow(radius: 2, y: 1)
        .padding(4)
        .accessibilityLabel("Dikteyi başlat")
    }
}

@MainActor
final class HUD {
    let model = HUDModel()
    private lazy var panel = FloatingPanel(size: CGSize(width: 460, height: 72), content: HUDView(model: model))
    private var hideWork: DispatchWorkItem?

    func show(_ text: String, recording: Bool, hideAfter seconds: Double? = nil) {
        hideWork?.cancel()
        model.text = text
        model.recording = recording
        if !recording { model.level = 0 }
        let mouse = NSEvent.mouseLocation
        if !panel.isVisible, let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? .main {
            let area = screen.visibleFrame
            panel.setFrameOrigin(CGPoint(x: area.midX - panel.frame.width / 2, y: area.minY + 24))
        }
        panel.orderFrontRegardless()
        if let seconds {
            let work = DispatchWorkItem { [weak self] in self?.hide() }
            hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
        }
    }

    func hide() {
        hideWork?.cancel()
        panel.orderOut(nil)
    }
}

/// Bir yazı alanına tıklanınca yanında beliren mikrofon düğmesi.
@MainActor
final class MicButton {
    var onClick: () -> Void = {}
    private lazy var panel = FloatingPanel(
        size: CGSize(width: 36, height: 36),
        content: MicButtonView { [weak self] in self?.hide(); self?.onClick() })
    private var hideWork: DispatchWorkItem?

    func show(for field: FocusedField) {
        guard let primary = NSScreen.screens.first else { return }
        // Erişilebilirlik koordinatları sol üstten, AppKit sol alttan başlar.
        let frame = CGRect(x: field.frame.minX, y: primary.frame.maxY - field.frame.maxY,
                           width: field.frame.width, height: field.frame.height)
        let mouse = NSEvent.mouseLocation
        let area = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? primary).visibleFrame
        let size = panel.frame.size
        // Tek satırlık alanlarda dikey ortala, büyük alanlarda sağ üst köşeye koy.
        let y = frame.height < 60 ? frame.midY - size.height / 2 : frame.maxY - size.height - 4
        let outside = frame.maxX + 4
        let x = outside + size.width <= area.maxX ? outside : frame.maxX - size.width - 4
        panel.setFrameOrigin(CGPoint(x: min(max(x, area.minX), area.maxX - size.width),
                                     y: min(max(y, area.minY), area.maxY - size.height)))
        panel.orderFrontRegardless()

        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: work)
    }

    func hide() {
        hideWork?.cancel()
        panel.orderOut(nil)
    }
}
