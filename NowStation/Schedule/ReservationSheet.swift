import SwiftUI

/** 예약 만들기·고치기. 반복은 iOS 알람처럼 "반복" 줄 → 요일 목록(시트 안에서 화면이 바뀜). */
struct ReservationSheet: View {
    @Bindable var editor: ReservationEditor
    let today: Date
    let onClose: () -> Void
    @State private var notificationsOff = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            ScrollView {
                Group {
                    switch editor.page {
                    case .main: main
                    case .repeatDays: repeatDays
                    }
                }
                .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 20)
            }
            .background(Color.white)
            .foregroundStyle(Color.ink)
            if editor.dialOpen {
                Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { editor.dialOpen = false }
                TimeDialCard(initial: editor.minuteOfDay, onCancel: { editor.dialOpen = false }) {
                    editor.minuteOfDay = $0
                    editor.dialOpen = false
                }
                .padding(.horizontal, 16)
                .transition(.scale(scale: 0.95).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: editor.dialOpen)
        .alert("알림이 꺼져 있어요", isPresented: $notificationsOff) {
            Button("설정 열기") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("닫기", role: .cancel) {}
        } message: {
            Text("예약한 시각에 알려 드리려면 알림을 허용해 주세요.")
        }
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(editor.reservationId == nil ? "출발 예약" : "예약 고치기").font(.system(size: 21, weight: .black))
                HStack(spacing: 6) {
                    Text("\(editor.origin.name) → \(editor.destination.name)").font(.system(size: 15, weight: .bold))
                    ForEach(Array(Set(editor.origin.lines + editor.destination.lines)).sorted(), id: \.self) {
                        Circle().fill(Color.line($0)).frame(width: 8, height: 8)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                label("나갈 시각")
                HStack(spacing: 10) {
                    stepButton("−5분") { editor.step(-Reservation.step) }
                    Button { editor.dialOpen = true } label: {
                        Text(TimeText.of(editor.minuteOfDay)).font(.system(size: 30, weight: .black)).monospacedDigit()
                            .foregroundStyle(Color.ink)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Color.ground, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .accessibilityHint("나갈 시각 고르기")
                    stepButton("+5분") { editor.step(Reservation.step) }
                }
            }

            VStack(spacing: 0) {
                Button { editor.page = .repeatDays } label: {
                    HStack(spacing: 8) {
                        Text("반복").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ink)
                        Spacer()
                        Text(RepeatLabel.of(editor.days)).font(.system(size: 15)).foregroundStyle(Color.muted)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(hex: 0x8A93A6))
                    }
                    .padding(.leading, 16).padding(.trailing, 14).frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // 한 번짜리는 오늘만(개발자 결정: 내일은 고르지 않음). 오늘 칩은 무엇이 정해졌는지 보여 주려고 남긴다
                if editor.days.isEmpty {
                    HStack {
                        Text("날짜").font(.system(size: 14)).foregroundStyle(Color.muted)
                        Spacer()
                        chip("오늘(\(RepeatLabel.short(Reservation.weekday(of: today))))", selected: true)
                    }
                    .padding(.leading, 16).padding(.trailing, 12).padding(.bottom, 12)
                }
            }
            .background(Color.ground, in: RoundedRectangle(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 10) {
                label("미리 알림")
                HStack(spacing: 8) {
                    ForEach(Reservation.leads, id: \.self) { n in
                        Button { editor.lead = n } label: { chip("\(n)분 전", selected: editor.lead == n) }.buttonStyle(.plain)
                    }
                }
            }

            Text(editor.summary)
                .font(.system(size: 14)).lineSpacing(4)
                .foregroundStyle(editor.canSave ? Color(hex: 0x2A3348) : .red)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color.ground, in: RoundedRectangle(cornerRadius: 12))

            VStack(spacing: 4) {
                Button {
                    Task {
                        switch await editor.save() {
                        case .saved: onClose()
                        case .notificationsOff: notificationsOff = true
                        case .blocked: break
                        }
                    }
                } label: {
                    Text("저장").font(.system(size: 17, weight: .bold))
                        .foregroundStyle(editor.canSave ? Color.white : Color.muted.opacity(0.6))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(editor.canSave ? Color.brand : Color(hex: 0xE6E9EF), in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(!editor.canSave)
                if editor.reservationId != nil {
                    Button(role: .destructive) {
                        editor.delete()
                        onClose()
                    } label: {
                        Text("예약 삭제").font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
        }
    }

    private var repeatDays: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 4) {
                Button { editor.page = .main } label: {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color.ink)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("뒤로")
                Text("반복").font(.system(size: 21, weight: .black))
            }
            .padding(.leading, -12)
            VStack(spacing: 0) {
                ForEach(RepeatLabel.order, id: \.self) { day in
                    let on = editor.days.contains(day)
                    Button { editor.toggle(day) } label: {
                        HStack {
                            Text("매주 \(RepeatLabel.short(day))요일").font(.system(size: 16)).foregroundStyle(Color.ink)
                            Spacer()
                            if on { Image(systemName: "checkmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.brand) }
                        }
                        .padding(.horizontal, 16).frame(minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    if day != 7 { Rectangle().fill(Color(hex: 0xE6EAF1)).frame(height: 1).padding(.leading, 16) }
                }
            }
            .background(Color.ground, in: RoundedRectangle(cornerRadius: 14))
            Text("요일을 고르면 오늘부터 끌 때까지 그 요일마다 알려요. 하나도 고르지 않으면 한 번만 알려요.")
                .font(.system(size: 13)).foregroundStyle(Color.muted).padding(.horizontal, 4)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .bold)).foregroundStyle(Color.muted)
    }

    private func stepButton(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.system(size: 13, weight: .bold)).foregroundStyle(Color(hex: 0x2A3348))
                .frame(width: 52, height: 52)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0xD5DCE8), lineWidth: 1.5))
        }
    }

    private func chip(_ text: String, selected: Bool) -> some View {
        Text(text).font(.system(size: 14, weight: .bold))
            .foregroundStyle(selected ? Color.white : Color(hex: 0x2A3348))
            .padding(.horizontal, 14).frame(height: 40)
            .background(selected ? Color.brand : Color.white, in: Capsule())
            .overlay(Capsule().stroke(selected ? Color.brand : Color(hex: 0xD5DCE8), lineWidth: 1.5))
    }
}

/** 홈의 "예약" 칸. 예약이 없으면 칸째로 숨긴다(처음 쓰는 사람의 홈을 그대로). */
struct ReservationList: View {
    let reservations: Reservations
    let today: Date
    let onEdit: (Reservation) -> Void

    var body: some View {
        if !reservations.list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("예약").font(.subheadline.weight(.bold)).foregroundStyle(Color(hex: 0x2A3348)).padding(.horizontal, 4)
                ForEach(reservations.list) { r in row(r) }
            }
        }
    }

    private func row(_ r: Reservation) -> some View {
        let dim = r.enabled ? 1.0 : 0.5
        return HStack(spacing: 0) {
            Button { onEdit(r) } label: {
                HStack(spacing: 14) {
                    VStack(spacing: 0) {
                        Text(ReservationTexts.dayLabel(r, today: today)).font(.system(size: 12, weight: .bold))
                            .foregroundStyle(r.repeats ? Color.muted : Color.brand)
                        Text(TimeText.of(r.minuteOfDay).components(separatedBy: " ").last ?? "")
                            .font(.system(size: 22, weight: .black)).monospacedDigit().foregroundStyle(Color.ink)
                            .lineLimit(1).fixedSize() // 10:00이 두 줄로 갈라지지 않게
                        Text(TimeText.of(r.minuteOfDay).components(separatedBy: " ").first ?? "")
                            .font(.system(size: 11)).foregroundStyle(Color.muted)
                    }
                    .frame(minWidth: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(r.origin.name) → \(r.destination.name)").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ink)
                        Text(ReservationTexts.detail(r)).font(.system(size: 13)).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 16).padding(.vertical, 14)
                .contentShape(Rectangle())
                .opacity(dim)
            }
            .buttonStyle(.plain)
            .accessibilityHint("예약 고치기")
            Toggle("", isOn: Binding(get: { r.enabled }, set: { reservations.setEnabled(r.id, $0) }))
                .labelsHidden().tint(Color.brand)
                .padding(.trailing, 14)
                .accessibilityLabel("\(r.origin.name) → \(r.destination.name) 예약")
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
    }
}
