import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// Kayıtta kaç kişi konuştuğunu seçtiren kontrol. 0 = bilinmiyor (otomatik).
struct SpeakerCountPicker: View {
    @Binding var count: Int

    var body: some View {
        Picker("Kişi sayısı", selection: $count) {
            Text("1").tag(1)
            Text("2").tag(2)
            Text("3").tag(3)
            Text("4").tag(4)
            Text("Bilmiyorum").tag(0)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: 340)
    }
}

/// Seçilen ses dosyasını seans olarak eklemeden önce sorulanlar.
struct ImportSheet: View {
    @EnvironmentObject private var session: SessionController
    @Environment(\.dismiss) private var dismiss
    let pending: SessionController.PendingImport

    @State private var clientCode = ""
    @State private var speakerCount = 2
    @State private var consent = false
    @State private var duration: TimeInterval?
    @State private var isReadable = true

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Ses dosyası içe aktar")
                .font(.pkTitle(22))
                .foregroundStyle(Color.pkInk)

            HStack(spacing: 12) {
                Image(systemName: "waveform")
                    .foregroundStyle(Color.pkAccent)
                    .frame(width: 32, height: 32)
                    .background(Color.pkAccentSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(pending.url.lastPathComponent)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Color.pkInk)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(isReadable ? duration.map(Formatters.clock) ?? "—" : "Bu dosya okunamıyor")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(isReadable ? Color.pkMuted : Color.pkDanger)
                }
            }
            .card(padding: 12)

            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Danışan kodu", detail: "İsteğe bağlı")
                TextField("Danışan kodu", text: $clientCode, prompt: Text("ör. AY-03"))
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .frame(maxWidth: 220)
            }

            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Kayıtta kaç kişi konuşuyor?")
                SpeakerCountPicker(count: $speakerCount)
                Text("Bireysel seans için 2. Konuşmacılar sesten ayrılır; hangisinin siz olduğunu sonra seçebilirsiniz.")
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Toggle(isOn: $consent) {
                Text("Danışandan bu kaydın işlenmesi için açık rıza aldım.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.checkbox)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.pkAccentSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack {
                Text("Dosya Psikonot'un klasörüne kopyalanır; asıl dosyaya dokunulmaz.")
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Vazgeç", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button {
                    session.importAudio(
                        from: pending.url,
                        clientCode: clientCode,
                        speakerCount: speakerCount == 0 ? nil : speakerCount
                    )
                    dismiss()
                } label: {
                    Text("İçe aktar ve çevir")
                        .padding(.horizontal, 14)
                }
                .buttonStyle(ProminentButtonStyle())
                .fixedSize()
                .disabled(!consent || !isReadable)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 480)
        .background(Color.pkPaper)
        .tint(.pkAccent)
        .task {
            if let file = try? AVAudioFile(forReading: pending.url), file.fileFormat.sampleRate > 0 {
                duration = Double(file.length) / file.fileFormat.sampleRate
            } else {
                isReadable = false
            }
        }
    }
}

extension View {
    /// Ana pencereye dosya seçme, sürükle-bırak ve içe aktarma penceresini ekler.
    func audioImport(_ session: SessionController) -> some View {
        modifier(AudioImportModifier(session: session))
    }
}

private struct AudioImportModifier: ViewModifier {
    @ObservedObject var session: SessionController

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $session.isImporterPresented, allowedContentTypes: [.audio]) { result in
                if case let .success(url) = result {
                    session.pendingImport = .init(url: url)
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard !session.isRecording,
                      let url = urls.first(where: { UTType(filenameExtension: $0.pathExtension)?.conforms(to: .audio) == true })
                else { return false }
                session.pendingImport = .init(url: url)
                return true
            }
            .sheet(item: $session.pendingImport) { pending in
                ImportSheet(pending: pending)
                    .environmentObject(session)
            }
    }
}
