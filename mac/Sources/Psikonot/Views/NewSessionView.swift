import SwiftUI

/// Yeni seans: boş bir not gibi açılır. Danışan kodu başlık olarak yazılır, ayarlar
/// başlığın altında özellik satırlarıdır.
struct NewSessionView: View {
    @EnvironmentObject private var session: SessionController
    @FocusState private var titleFocused: Bool

    var body: some View {
        DocumentPage {
            UpcomingEventsBar(calendar: session.calendar)
                .pkAppear()

            VStack(alignment: .leading, spacing: 10) {
                Text(dateLine)
                    .font(.pkMeta.weight(.medium))
                    .foregroundStyle(session.preparedEvent == nil ? Color.pkMuted : Color.pkAccent)
                    .contentTransition(.opacity)
                HStack(spacing: 14) {
                    // Kod yazıldıkça rozet belirir; kenar çubuğunda ve seans sayfasında aynı renkte.
                    ZStack {
                        if session.clientCode.isBlank {
                            Circle()
                                .strokeBorder(Color.pkFaint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                                .transition(.opacity)
                        } else {
                            Monogram(title: session.clientCode, size: 46)
                                .transition(.pkPop)
                        }
                    }
                    .frame(width: 46, height: 46)
                    .pkAnimation(.pkSpring, value: session.clientCode.isBlank)
                    .pkAnimation(.pkFade, value: session.clientCode)

                    TextField("Danışan kodu", text: $session.clientCode, prompt: Text("Danışan kodu").foregroundStyle(Color.pkFaint))
                        .textFieldStyle(.plain)
                        .font(.pkDocTitle)
                        .foregroundStyle(Color.pkInk)
                        .focused($titleFocused)
                        .accessibilityHint("İsteğe bağlı. Danışanın adını değil, size anlam ifade eden bir kısaltma yazın.")
                    ClientPickerMenu(code: $session.clientCode)
                }
                ClientMatchLine()
            }
            .pkAnimation(.pkFade, value: session.preparedEvent?.id)
            .padding(.bottom, 28)
            .pkAppear()

            VStack(spacing: 0) {
                PropertyRow(title: "Seans türü", systemImage: "rectangle.on.rectangle") {
                    Picker("Seans türü", selection: $session.mode) {
                        ForEach(SessionMode.recordable) { mode in
                            Label(mode.title, systemImage: mode.systemImage).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                PropertyRow(title: "Sizin sesiniz", systemImage: "mic") {
                    Text(session.microphoneName)
                        .foregroundStyle(Color.pkMuted)
                        .lineLimit(1)
                }
                if session.mode == .online {
                    PropertyRow(title: "Danışanın sesi", systemImage: "speaker.wave.2") {
                        Picker("Danışanın sesi", selection: $session.sourceID) {
                            Text("Tüm bilgisayar sesi").tag(SessionController.allSystemAudioID)
                            if !session.apps.isEmpty {
                                Divider()
                                ForEach(session.apps) { app in
                                    Text(app.name).tag(app.id)
                                }
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                    .transition(.pkRise)
                } else {
                    PropertyRow(title: "Konuşan kişi", systemImage: "person.2") {
                        SpeakerCountPicker(count: $session.inPersonSpeakerCount)
                    }
                    .transition(.pkRise)
                }
                PropertyRow(title: "Süre", systemImage: "clock") {
                    if let event = session.preparedEvent {
                        Text("\(Int((event.end.timeIntervalSince(event.start) / 60).rounded())) dk · takvimden")
                            .foregroundStyle(Color.pkMuted)
                            .monospacedDigit()
                    } else {
                        durationPicker(minutes: $session.plannedMinutes)
                            .help("Kalan süre kayıt sırasında görünür. Seans kendiliğinden bitmez.")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.pkFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.bottom, 12)
            .pkAnimation(.pkSpring, value: session.mode)
            .pkAppear(delay: 0.05)

            Text(session.mode == .online
                 ? "Sesiniz mikrofondan, danışanın sesi görüşme uygulamasından ayrı kaydedilir. Kulaklık kullanırsanız iki ses birbirine karışmaz."
                 : "Mac'in mikrofonu odadaki konuşmayı kaydeder; konuşmacılar sonra sesten ayrılır.")
                .font(.pkMeta)
                .foregroundStyle(Color.pkMuted)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .pkAnimation(.pkFade, value: session.mode)
                .padding(.bottom, 28)
                .pkAppear(delay: 0.05)

            VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: $session.consentConfirmed) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Danışandan seans kaydı için açık rıza aldım.")
                            .font(.pkBody.weight(.medium))
                            .foregroundStyle(Color.pkInk)
                        Text("Her seans için ayrıca onaylanır ve seansla birlikte saklanır.")
                            .font(.pkMeta)
                            .foregroundStyle(Color.pkMuted)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(.checkbox)

                HStack(spacing: 12) {
                    Button {
                        Task { await session.start() }
                    } label: {
                        Label(session.isStarting ? "Başlatılıyor…" : "Kaydı başlat", systemImage: "record.circle")
                            .padding(.horizontal, 6)
                    }
                    .pkProminentButtonStyle()
                    .controlSize(.large)
                    .disabled(!session.consentConfirmed || session.isStarting)
                    .keyboardShortcut(.defaultAction)

                    Button("Ses dosyası içe aktar…") {
                        session.isImporterPresented = true
                    }
                    .buttonStyle(.textLink)
                    .font(.callout)
                }

                if let message = session.errorMessage {
                    ErrorBanner(message: message)
                        .transition(.pkRise)
                }
            }
            .pkAnimation(.pkSpring, value: session.errorMessage)
            .padding(.bottom, 40)
            .pkAppear(delay: 0.1)

            Divider()
                .padding(.bottom, 24)

            AfterSessionSteps(transcription: session.transcription)
                .pkAppear(delay: 0.15)
        }
        .navigationTitle("")
        .onAppear { session.refresh() }
    }

    private var dateLine: String {
        guard let event = session.preparedEvent else { return Formatters.documentDate(Date()) }
        return "Bugün \(event.timeRange) · Takvimden"
    }

}

/// Kod alanının altı: kod bir danışana aitse onun özeti; yeniyse isim etiketi alanı.
private struct ClientMatchLine: View {
    @EnvironmentObject private var session: SessionController

    var body: some View {
        Group {
            if let client = session.matchedClient {
                let past = session.sessions(of: client)
                HStack(spacing: 6) {
                    if let label = client.trimmedLabel {
                        Text(label)
                            .foregroundStyle(Color.pkInk)
                        Text("·")
                    }
                    Text(past.first.map { "\(past.count + 1). seans · son seans \(Formatters.shortDate($0.record.startedAt))" } ?? "İlk seans")
                        .monospacedDigit()
                    Button("Danışan sayfası") {
                        session.sidebarMode = .clients
                        session.selection = .client(client.id)
                    }
                    .buttonStyle(.textLink)
                }
                .font(.pkMeta)
                .foregroundStyle(Color.pkMuted)
                .transition(.opacity)
            } else if !session.clientCode.isBlank {
                HStack(spacing: 8) {
                    Text("Yeni danışan olarak eklenecek.")
                        .foregroundStyle(Color.pkMuted)
                    TextField("İsim etiketi", text: $session.newClientLabel, prompt: Text("İsim etiketi (isteğe bağlı)"))
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                        .help("Yalnızca bu Mac'te, ana pencerede görünür. Kayıt ekranında, bildirimlerde ve seans dosyalarında yer almaz.")
                }
                .font(.pkMeta)
                .transition(.opacity)
            } else {
                Text(hint)
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkFaint)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        .pkAnimation(.pkFade, value: session.matchedClient?.id)
        .pkAnimation(.pkFade, value: session.clientCode.isBlank)
    }

    private var hint: String {
        if let event = session.preparedEvent, event.suggestedCode == nil {
            return "Kodu bir kez yazın; takvimdeki “\(event.title)” etkinlikleri için hatırlanır. Ad hiçbir yerde saklanmaz."
        }
        return session.clients.isEmpty
            ? "İsteğe bağlı. Adı değil, size anlam ifade eden bir kısaltma yazın, ör. AY-03."
            : "Kodu yazın ya da sağdaki menüden danışan seçin."
    }
}

/// Seansın planlanan süresi. Kayıt sırasında kalan süre gösterilir, süre geçince hatırlatılır.
/// Ayrı bir `View` yapısı değil: öyle olunca açılır menü soluk (pasif) çiziliyordu.
@MainActor
func durationPicker(minutes: Binding<Int>) -> some View {
    Picker("Süre", selection: minutes) {
        ForEach(SessionController.durationOptions, id: \.self) { option in
            Text("\(option) dk").tag(option)
        }
    }
    .labelsHidden()
    .fixedSize()
}

/// "Seans türü ……… [Online | Yüz yüze]" satırı. Notion ve Craft'taki özellik listesi gibi.
private struct PropertyRow<Value: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder let value: () -> Value

    var body: some View {
        HStack(spacing: 0) {
            Label(title, systemImage: systemImage)
                .font(.pkBody)
                .foregroundStyle(Color.pkMuted)
                .frame(width: 160, alignment: .leading)
            value()
                .font(.pkBody)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 36)
    }
}

/// Seanstan sonra ne olacağı: kayıt, metne çevirme, not taslağı. Ayrıca model durumu.
private struct AfterSessionSteps: View {
    @ObservedObject var transcription: TranscriptionService

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Seans bitince")
                .font(.pkHeading)
                .foregroundStyle(Color.pkInk)
            VStack(alignment: .leading, spacing: 12) {
                Step(number: 1, title: "Kayıt bu Mac'te saklanır", detail: "Yedeklere girmez, kimseyle paylaşılmaz.")
                Step(number: 2, title: "Türkçe metne çevrilir", detail: "Bu Mac'te; ses hiçbir sunucuya gitmez.")
                Step(number: 3, title: "Not taslağı hazırlanır", detail: "Yakında. Siz onaylamadan hiçbir yere kaydedilmez.", upcoming: true)
            }
            ModelStatusRow(transcription: transcription)
                .padding(.top, 4)
        }
    }

    private struct Step: View {
        let number: Int
        let title: String
        let detail: String
        var upcoming = false

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(number)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(upcoming ? Color.pkFaint : Color.pkAccent)
                    .frame(width: 20, height: 20)
                    .background((upcoming ? Color.pkFill : Color.pkAccentSoft), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.pkBody)
                        .foregroundStyle(upcoming ? Color.pkMuted : Color.pkInk)
                    Text(detail)
                        .font(.pkMeta)
                        .foregroundStyle(Color.pkMuted)
                }
            }
        }
    }
}
