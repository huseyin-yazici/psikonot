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
        .frame(maxWidth: 300)
    }
}

/// Seçilen ses dosyasını seans olarak eklemeden önce sorulanlar.
struct ImportSheet: View {
    @EnvironmentObject private var session: SessionController
    @Environment(\.dismiss) private var dismiss
    let pending: SessionController.PendingImport

    @State private var clientCode = ""
    @State private var clientLabel = ""
    @State private var speakerCount = 2
    @State private var consent = false
    @State private var duration: TimeInterval?
    @State private var isReadable = true
    @State private var isImporting = false

    private var isVideo: Bool { MediaImport.isVideo(pending.url) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(isVideo ? "Video kaydını içe aktar" : "Ses dosyası içe aktar")
                    .font(.pkWindowTitle)
                    .foregroundStyle(Color.pkInk)
                Text(isVideo
                     ? "Videodan yalnızca ses alınır; görüntü kopyalanmaz. Asıl dosyaya dokunulmaz."
                     : "Dosya Psikonot'un klasörüne kopyalanır; asıl dosyaya dokunulmaz.")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkMuted)
            }
            .padding(.bottom, 16)

            HStack(spacing: 10) {
                Image(systemName: isVideo ? "film" : "waveform")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.pkAccent)
                    .frame(width: 32, height: 32)
                    .background(Color.pkAccentSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(pending.url.lastPathComponent)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.pkInk)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(isReadable ? duration.map(Formatters.clock) ?? "—" : (isVideo ? "Bu videoda okunabilir ses yok" : "Bu dosya okunamıyor"))
                        .font(.pkMeta)
                        .monospacedDigit()
                        .foregroundStyle(isReadable ? Color.pkMuted : Color.pkDanger)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(Color.pkFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.bottom, 20)

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    Text("Danışan kodu")
                        .foregroundStyle(Color.pkMuted)
                        .gridColumnAlignment(.trailing)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            TextField("Danışan kodu", text: $clientCode, prompt: Text("ör. AY-03"))
                                .textFieldStyle(.roundedBorder)
                                .labelsHidden()
                                .frame(maxWidth: 200)
                            ClientPickerMenu(code: $clientCode)
                        }
                        if let client = session.client(matchingCode: clientCode) {
                            Text(client.trimmedLabel.map { "\($0) · mevcut danışan" } ?? "Mevcut danışan")
                                .font(.pkMeta)
                                .foregroundStyle(Color.pkMuted)
                        } else if !clientCode.isBlank {
                            TextField("İsim etiketi", text: $clientLabel, prompt: Text("Yeni danışan · isim etiketi (isteğe bağlı)"))
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 260)
                        } else {
                            Text("İsteğe bağlı. Adı değil, kodu yazın.")
                                .font(.pkMeta)
                                .foregroundStyle(Color.pkFaint)
                        }
                    }
                }
                GridRow {
                    Text("Konuşan kişi")
                        .foregroundStyle(Color.pkMuted)
                    VStack(alignment: .leading, spacing: 4) {
                        SpeakerCountPicker(count: $speakerCount)
                        Text("Konuşmacılar sesten ayrılır; hangisinin siz olduğunu sonra seçersiniz.")
                            .font(.pkMeta)
                            .foregroundStyle(Color.pkFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                GridRow {
                    Text("Rıza")
                        .foregroundStyle(Color.pkMuted)
                    Toggle(isOn: $consent) {
                        Text("Danışandan bu kaydın işlenmesi için açık rıza aldım.")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .toggleStyle(.checkbox)
                }
            }
            .font(.system(size: 13))
            .padding(.bottom, 24)

            HStack {
                Spacer()
                Button("Vazgeç", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .controlSize(.large)
                    .disabled(isImporting)
                Button(isImporting ? "Ses ayrılıyor…" : "İçe aktar ve çevir") {
                    isImporting = true
                    Task {
                        await session.importAudio(
                            from: pending.url,
                            clientCode: clientCode,
                            clientLabel: clientLabel,
                            speakerCount: speakerCount == 0 ? nil : speakerCount
                        )
                        dismiss()
                    }
                }
                .pkProminentButtonStyle()
                .controlSize(.large)
                .disabled(!consent || !isReadable || isImporting)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 500)
        .background(Color.pkPaper)
        .tint(.pkAccentFill)
        .interactiveDismissDisabled(isImporting)
        .task {
            if let seconds = await MediaImport.audioDuration(of: pending.url) {
                duration = seconds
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
            .fileImporter(isPresented: $session.isImporterPresented, allowedContentTypes: MediaImport.acceptedTypes) { result in
                if case let .success(url) = result {
                    session.pendingImport = .init(url: url)
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard !session.isRecording,
                      let url = urls.first(where: MediaImport.isAccepted)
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
