import AppKit
import SwiftUI

extension CalendarEvent {
    /// "Zoom", "Online" ya da "Yüz yüze".
    var placeTitle: String { meeting?.title ?? "Yüz yüze" }
    var placeImage: String { meeting == nil ? "person.2" : "video" }
}

/// Yeni seans sayfasının üstü: bugünün seansları ya da takvimi bağlama önerisi.
struct UpcomingEventsBar: View {
    @EnvironmentObject private var session: SessionController
    @ObservedObject var calendar: CalendarService

    var body: some View {
        Group {
            if calendar.isEnabled, calendar.access == .granted {
                events
            } else if !calendar.isPromptDismissed {
                prompt
            }
        }
        .onAppear { session.prepareCurrentEventIfIdle() }
        .onChange(of: calendar.upcoming) { _, _ in session.prepareCurrentEventIfIdle() }
    }

    @ViewBuilder
    private var events: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label("Bugün takviminizde", systemImage: "calendar")
                    .font(.pkMeta.weight(.medium))
                    .foregroundStyle(Color.pkMuted)
                Spacer()
                Menu {
                    Button("Takvimi yenile") { calendar.reload() }
                    Button("Takvimi kullanma") { calendar.disable() }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 11, weight: .semibold))
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .foregroundStyle(Color.pkMuted)
                .help("Takvim seçenekleri")
            }
            if calendar.upcoming.isEmpty {
                Text("Bugün için başka etkinlik yok.")
                    .font(.pkMeta)
                    .foregroundStyle(Color.pkFaint)
            } else {
                FlowRow(spacing: 8) {
                    ForEach(calendar.upcoming.prefix(4)) { event in
                        EventPill(event: event, isSelected: session.preparedEvent?.id == event.id) {
                            if session.preparedEvent?.id == event.id {
                                session.clearPreparedEvent()
                            } else {
                                session.prepare(event)
                            }
                        }
                    }
                }
                .pkAnimation(.pkSpring, value: session.preparedEvent?.id)
            }
        }
        .padding(.bottom, 28)
        .transition(.pkRise)
    }

    private var prompt: some View {
        Callout(systemImage: "calendar") {
            Text(calendar.access == .denied ? "Takvim izni kapalı." : "Takviminizi bağlayın; sıradaki seans hazır gelsin.")
                .fontWeight(.semibold)
            Text(calendar.access == .denied
                 ? "Sistem Ayarları → Gizlilik ve Güvenlik → Takvimler bölümünden Psikonot'a izin verebilirsiniz."
                 : "Danışan kodu, seans türü ve görüşme uygulaması takvimden gelir. Takvim yalnızca bu Mac'te okunur; hiçbir şey yazılmaz, danışan adları saklanmaz.")
                .font(.pkMeta)
                .foregroundStyle(Color.pkMuted)
            HStack(spacing: 12) {
                if calendar.access == .denied {
                    Button("Sistem Ayarları'nı aç") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                    }
                    .buttonStyle(.textLink)
                } else {
                    Button("Takvimi bağla") {
                        Task { await calendar.enable() }
                    }
                    .buttonStyle(.bordered)
                }
                Button("Şimdi değil") { calendar.dismissPrompt() }
                    .buttonStyle(.textLink)
                    .foregroundStyle(Color.pkMuted)
            }
            .font(.pkMeta)
            .padding(.top, 4)
        }
        .padding(.bottom, 28)
        .transition(.pkRise)
    }
}

/// Bugünün bir etkinliği: "14:05 · DK-02 · Zoom". Seçiliyse vurgu renginde.
private struct EventPill: View {
    let event: CalendarEvent
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.displayTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text(event.timeRange)
                            .monospacedDigit()
                        Text("·")
                        Image(systemName: event.placeImage)
                            .font(.system(size: 9, weight: .semibold))
                        Text(event.placeTitle)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(isSelected ? Color.pkAccent : Color.pkMuted)
                }
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13))
                        .transition(.pkPop)
                }
            }
            .foregroundStyle(isSelected ? Color.pkAccent : Color.pkInk)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .modifier(PKSelectableGlass(isSelected: isSelected, isHovering: isHovering))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .pkAnimation(.pkFade, value: isHovering)
        .help(isSelected ? "Takvimsiz başla" : "Bu seansı hazırla")
        .accessibilityLabel("\(event.displayTitle), \(event.timeRange), \(event.placeTitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Kenar çubuğundaki "Takvim" bölümü: bugünün sıradaki seansları.
struct CalendarSidebarRow: View {
    @EnvironmentObject private var session: SessionController
    let event: CalendarEvent

    var body: some View {
        Button {
            session.prepare(event)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Formatters.time(event.start))
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(event.isCurrent() ? Color.pkAccent : Color.pkMuted)
                    .frame(width: 40, alignment: .leading)
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.displayTitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.pkInk)
                        .lineLimit(1)
                    Label(event.placeTitle, systemImage: event.placeImage)
                        .labelStyle(SmallIconLabelStyle())
                        .font(.system(size: 11))
                        .foregroundStyle(Color.pkFaint)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if event.isCurrent() {
                    Text("Şimdi")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.pkAccent)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.pkAccent.opacity(0.14), in: Capsule())
                }
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Bu seansı hazırla")
    }
}
