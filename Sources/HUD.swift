import AppKit
import SwiftUI

final class HUDModel: ObservableObject {
    @Published var listening = false
    @Published var processing = false
    @Published var stableText = ""
    @Published var tailText = ""
    @Published var hint: String?
    @Published var elapsed: String?
    @Published var languageBadge: String?
}

/// Minimal floating pill that shows live dictation text above the Dock.
final class HUDController {
    private let model = HUDModel()
    private var panel: NSPanel?
    private var hostingView: NSHostingView<HUDView>?
    private var hideWork: DispatchWorkItem?
    private var layoutWork: DispatchWorkItem?

    init() {
        let host = NSHostingView(rootView: HUDView(model: model))
        host.wantsLayer = true
        hostingView = host

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 60),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.alphaValue = 0
        self.panel = panel
    }

    // MARK: - Public states

    func showListening(stable: String = "", tail: String = "") {
        hideWork?.cancel()
        var changed = false
        if !model.listening { model.listening = true; changed = true }
        if model.processing { model.processing = false }
        if model.hint != nil { model.hint = nil; changed = true }
        if model.stableText != stable { model.stableText = stable; changed = true }
        if model.tailText != tail { model.tailText = tail; changed = true }
        if changed || panel?.isVisible != true {
            present()
            scheduleLayout()
        }
    }

    func showHint(_ hint: String) {
        hideWork?.cancel()
        model.listening = false
        model.processing = false
        model.stableText = ""
        model.tailText = ""
        model.elapsed = nil
        model.languageBadge = nil
        model.hint = hint
        present()
        scheduleHide(after: 2.6)
    }

    func showProcessing() {
        hideWork?.cancel()
        model.listening = false
        model.processing = true
        model.hint = nil
        present()
    }

    func showDone(_ text: String) {
        hideWork?.cancel()
        model.listening = false
        model.processing = false
        model.stableText = text
        model.tailText = ""
        model.elapsed = nil
        model.languageBadge = nil
        model.hint = nil
        present()
        scheduleHide(after: 1.0)
    }

    func showError(_ message: String) {
        showHint(message)
    }

    /// Elapsed recording time shown on the right side of the pill (e.g. "1:23").
    func setElapsed(_ value: String?) {
        guard model.elapsed != value else { return }
        model.elapsed = value
        if let panel, panel.isVisible { scheduleLayout() }
    }

    /// Detected language badge ("UZ/RU", "EN", ...).
    func setLanguageBadge(_ value: String?) {
        guard model.languageBadge != value else { return }
        model.languageBadge = value
        if let panel, panel.isVisible { scheduleLayout() }
    }

    func hideNow() {
        hideWork?.cancel()
        layoutWork?.cancel()
        model.elapsed = nil
        model.languageBadge = nil
        panel?.alphaValue = 0
        panel?.orderOut(nil)
    }

    // MARK: - Presentation

    private func present() {
        guard let panel else { return }
        scheduleLayout()
        if !panel.isVisible {
            layoutNow()
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                panel.animator().alphaValue = 1
            }
        } else if panel.alphaValue < 1 {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                panel.animator().alphaValue = 1
            }
        }
    }

    private func scheduleLayout() {
        layoutWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.layoutNow() }
        layoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
    }

    private func layoutNow() {
        guard let panel, let host = hostingView else { return }
        host.layoutSubtreeIfNeeded()
        var size = host.fittingSize
        size.width = min(max(size.width, 150), 620)
        size.height = min(max(size.height, 40), 200)
        let screen = NSScreen.main ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = NSRect(x: vf.midX - size.width / 2, y: vf.minY + 78, width: size.width, height: size.height)
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
        }
        if host.frame.size != size {
            host.frame = NSRect(origin: .zero, size: size)
        }
    }

    private func scheduleHide(after delay: TimeInterval) {
        let work = DispatchWorkItem { [weak self] in self?.fadeOut() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func fadeOut() {
        guard let panel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            panel.animator().alphaValue = 0
        }, completionHandler: {
            panel.orderOut(nil)
        })
    }
}

struct HUDView: View {
    @ObservedObject var model: HUDModel
    @State private var pulse = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Circle()
                .fill(Color.white)
                .frame(width: 7, height: 7)
                .opacity(model.listening ? (pulse ? 0.95 : 0.3) : 0.3)

            content

            if let badge = model.languageBadge, model.listening {
                Text(badge)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.42))
                    .padding(.leading, 2)
            }
            if let elapsed = model.elapsed, model.listening {
                Text(elapsed)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.4))
                    .padding(.leading, 2)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 560, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .fill(Color(red: 0.08, green: 0.08, blue: 0.09).opacity(0.93))
                .overlay(
                    RoundedRectangle(cornerRadius: 21, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
        .padding(12)
        .shadow(color: .black.opacity(0.28), radius: 14, y: 5)
        .onChange(of: model.listening) { _, listening in
            if listening {
                pulse = false
                withAnimation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            } else {
                pulse = false
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let hint = model.hint {
            Text(hint)
                .font(.system(size: 13.5))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(2)
        } else if model.stableText.isEmpty && model.tailText.isEmpty {
            Text(model.processing ? "…" : "Tinglayapman…")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.55))
        } else {
            (
                Text(model.stableText).foregroundColor(.white)
                + Text(model.tailText.isEmpty ? "" : (model.stableText.isEmpty ? "" : " ") + model.tailText)
                    .foregroundColor(.white.opacity(0.55))
            )
            .font(.system(size: 15, weight: .regular))
            .lineLimit(3)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: 500, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
