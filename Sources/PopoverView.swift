import AppKit
import SwiftUI

final class PopoverModel: ObservableObject {
    @Published var isRecording = false
    @Published var language: LanguageMode = SettingsStore.shared.language
}

struct PopoverView: View {
    @ObservedObject var model: PopoverModel
    @ObservedObject var store = TranscriptStore.shared
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Snoopy")
                    .font(.system(size: 15, weight: .semibold))
                if model.isRecording {
                    Text("● Yozilmoqda")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.red)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                Button {
                    AppState.shared.toggleFromUI()
                    onClose()
                } label: {
                    Label(model.isRecording ? "Toʻxtatish" : "Yozish", systemImage: model.isRecording ? "stop.fill" : "mic.fill")
                        .frame(minWidth: 92)
                }
                .buttonStyle(.borderedProminent)
                Spacer()
                Picker("", selection: $model.language) {
                    ForEach(LanguageMode.allCases, id: \.self) { mode in
                        Text(mode.shortTitle).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: 120)
                .onChange(of: model.language) { _, value in
                    SettingsStore.shared.language = value
                }
            }

            Divider().opacity(0.5)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("OXIRGI MATNLAR")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Tarix…") {
                        AppState.shared.showHistory()
                        onClose()
                    }
                    .buttonStyle(.link)
                    .font(.system(size: 11.5))
                }
                if store.history.isEmpty {
                    Text("Hali matn yoʻq")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    let recent = Array(store.history.prefix(3))
                    ForEach(Array(recent.enumerated()), id: \.element.id) { index, entry in
                        Button {
                            TextInserter.copyToClipboard(entry.text)
                            onClose()
                        } label: {
                            Text(entry.text)
                                .font(.system(size: 12))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Nusxalash")
                        if index < recent.count - 1 { Divider().opacity(0.25) }
                    }
                }
            }

            Divider().opacity(0.5)

            HStack(spacing: 14) {
                Button {
                    AppState.shared.showSettings()
                    onClose()
                } label: {
                    Label("Sozlamalar", systemImage: "gearshape")
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))

                Button {
                    UpdateChecker.shared.check(manual: true)
                    onClose()
                } label: {
                    Label("Yangilanish", systemImage: "arrow.triangle.2.circlepath")
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))

                Spacer()

                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("Chiqish")
            }
        }
        .padding(14)
        .frame(width: 330)
    }
}
