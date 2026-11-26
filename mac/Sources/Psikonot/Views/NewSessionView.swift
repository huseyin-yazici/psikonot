import SwiftUI

/// Seans başlatma ekranı.
struct NewSessionView: View {
    @EnvironmentObject private var session: SessionController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Yeni seans")
                        .font(.pkTitle(28))
                        .foregroundStyle(Color.pkInk)
                    Text("Seansı başlatın; Psikonot sizin ve danışanınızın sesini ayrı ayrı kaydetsin.")
                        .foregroundStyle(Color.pkMuted)
                    Button {
                        session.isImporterPresented = true
                    } label: {
                        Label("Kayıtlı bir ses dosyanız mı var? İçe aktarın", systemImage: "square.and.arrow.down")
                            .font(.callout)
                    }
                    .buttonStyle(.textLink)
                    .padding(.top, 2)
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Seans türü")
                    HStack(spacing: 12) {
                        ModeCard(
                            mode: .online,
                            detail: "Zoom, Meet, Teams. İki ses iki ayrı kanala kaydedilir."
                        )
                        ModeCard(
                            mode: .inPerson,
                            detail: "Mac'in mikrofonu odadaki konuşmayı kaydeder."
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "Danışan kodu", detail: "İsteğe bağlı")
                    TextField("Danışan kodu", text: $session.clientCode, prompt: Text("ör. AY-03"))
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.large)
                        .labelsHidden()
                        .frame(maxWidth: 240)
                    Text("Danışanın adını yazmayın; size anlam ifade eden bir kısaltma yeterli.")
                        .font(.caption)
                        .foregroundStyle(Color.pkMuted)
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Ses kanalları")
                    VStack(spacing: 0) {
                        ChannelSetupRow(channel: .therapist, detail: session.microphoneName) {
                            EmptyView()
                        }
                        if session.mode == .online {
                            Divider().padding(.vertical, 12)
                            ChannelSetupRow(channel: .client, detail: "Görüşme uygulamasının sesi") {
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
                        }
                    }
                    .card()
                    if session.mode == .online {
                        Label("Kulaklık kullanırsanız iki ses birbirine karışmaz.", systemImage: "headphones")
                            .font(.caption)
                            .foregroundStyle(Color.pkMuted)
                    }
                }

                if session.mode == .inPerson {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "Odada kaç kişi konuşacak?")
                        SpeakerCountPicker(count: $session.inPersonSpeakerCount)
                        Text("Tek mikrofonda konuşmacılar sesten ayrılır. Bireysel seans için 2; çift ya da aile terapisinde kişi sayısını seçin.")
                            .font(.caption)
                            .foregroundStyle(Color.pkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                ConsentBox()

                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        Task { await session.start() }
                    } label: {
                        Label(session.isStarting ? "Başlatılıyor…" : "Seansı başlat", systemImage: "record.circle")
                    }
                    .buttonStyle(ProminentButtonStyle())
                    .disabled(!session.consentConfirmed || session.isStarting)
                    .keyboardShortcut(.defaultAction)

                    if !session.consentConfirmed {
                        Text("Başlatmak için danışanın rızasını onaylayın.")
                            .font(.caption)
                            .foregroundStyle(Color.pkMuted)
                    }

                    if let message = session.errorMessage {
                        ErrorBanner(message: message)
                    }
                }

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Seanstan sonra")
                    VStack(alignment: .leading, spacing: 18) {
                        PipelineView(steps: [
                            PipelineStep(title: "Kayıt", detail: "İki kanal, bu Mac'te saklanır.", state: .done),
                            PipelineStep(title: "Metne çevirme", detail: "Türkçe, bu Mac'te. Ses dışarı çıkmaz.", state: .done),
                            PipelineStep(title: "Not taslağı", detail: "Seçtiğiniz şablonla. Yakında.", state: .upcoming),
                        ])
                        Divider()
                        ModelStatusRow(transcription: session.transcription)
                    }
                    .card()
                }
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.vertical, 36)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Yeni seans")
        .onAppear { session.refresh() }
    }
}

private struct ModeCard: View {
    @EnvironmentObject private var session: SessionController
    let mode: SessionMode
    let detail: String

    private var isSelected: Bool { session.mode == mode }

    var body: some View {
        Button {
            session.mode = mode
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: mode.systemImage)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(isSelected ? Color.pkAccentInk : Color.pkAccent)
                        .frame(width: 32, height: 32)
                        .background(isSelected ? Color.pkAccent : Color.pkAccentSoft, in: Circle())
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Color.pkAccent : Color.pkLine)
                        .font(.system(size: 16))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.pkInk)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color.pkMuted)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .background(isSelected ? Color.pkAccentSoft : Color.pkSurface,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? Color.pkAccent : Color.pkLine, lineWidth: isSelected ? 1.5 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.title) seans")
        .accessibilityHint(detail)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.easeOut(duration: 0.15), value: isSelected)
    }
}

private struct ChannelSetupRow<Trailing: View>: View {
    let channel: AudioChannel
    let detail: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: channel.systemImage)
                .font(.system(size: 12))
                .foregroundStyle(channel.color)
                .frame(width: 28, height: 28)
                .background(channel.color.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(channel.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.pkInk)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
                    .lineLimit(1)
            }
            Spacer()
            trailing()
        }
    }
}

private struct ConsentBox: View {
    @EnvironmentObject private var session: SessionController

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 18))
                .foregroundStyle(Color.pkAccent)
            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: $session.consentConfirmed) {
                    Text("Danışandan seans kaydı için açık rıza aldım.")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.pkInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .toggleStyle(.checkbox)
                Text("Rıza her seans için ayrıca onaylanır ve seans bilgisiyle birlikte saklanır.")
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.pkAccentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
