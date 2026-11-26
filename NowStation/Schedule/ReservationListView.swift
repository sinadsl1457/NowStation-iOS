import SwiftUI

/** 홈에 보이는 예약 수(개발자 결정: 많으면 홈이 길어져 4개까지, 나머지는 전체 목록에서). Android와 같다. */
let homeReservationLimit = 4

/** 홈의 "예약" 칸. 예약이 없으면 칸째로 숨긴다(처음 쓰는 사람의 홈을 그대로). 시각순 앞의 4개만, 전체 목록은 제목 오른쪽 "전체 N ›"으로. */
struct ReservationList: View {
    let reservations: Reservations
    let today: Date
    let onEdit: (Reservation) -> Void
    let onShowAll: () -> Void
    @State private var openId: String?

    var body: some View {
        if !reservations.list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("예약").font(.subheadline.weight(.bold)).foregroundStyle(Color(hex: 0x2A3348))
                    Spacer()
                    // 글자만 있는 가벼운 버튼이라 눌리는 자리는 넉넉히(44pt 높이)
                    Button(action: onShowAll) {
                        HStack(spacing: 2) {
                            Text("전체 \(reservations.list.count)").font(.system(size: 14, weight: .semibold))
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(Color.muted)
                        .padding(.leading, 10)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("예약 전체 보기, \(reservations.list.count)개")
                }
                .padding(.leading, 4)
                ForEach(reservations.list.prefix(homeReservationLimit)) { r in
                    SwipeReservationRow(r: r, today: today, reservations: reservations, openId: $openId, onEdit: onEdit)
                }
            }
        }
    }
}

/** 홈의 "전체 N"으로 들어오는 전체 예약 목록. 홈의 NavigationStack으로 오른쪽에서 밀려 들어온다(왼쪽 끝을 밀면 뒤로). 다 지우면 홈으로. */
struct ReservationListView: View {
    let reservations: Reservations
    let onEdit: (Reservation) -> Void
    @State private var openId: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("왼쪽으로 밀면 수정하거나 삭제할 수 있어요")
                    .font(.system(size: 13)).foregroundStyle(Color.muted)
                    .padding(.horizontal, 4).padding(.bottom, 2)
                ForEach(reservations.list) { r in
                    SwipeReservationRow(r: r, today: Date(), reservations: reservations, openId: $openId, onEdit: onEdit)
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
        }
        .background(Color.ground)
        .navigationTitle("예약 \(reservations.list.count)")
        .navigationBarTitleDisplayMode(.large)
        .onChange(of: reservations.list.isEmpty) { _, empty in if empty { dismiss() } }
    }
}

/**
 * 왼쪽으로 밀면 카드 옆에서 둥근 수정·삭제 버튼이 미는 만큼 커지며 나타난다(Android와 같은 모양). 반 넘게(또는 빠르게) 밀면 열린 채 멈추고 짧게 진동.
 * 한 번에 한 줄만 열린다(다른 줄을 밀기 시작하면 닫힘). 열린 줄을 누르면 닫기만 한다(실수로 시트가 뜨지 않게).
 * 카드가 List가 아니라 기본 swipeActions를 못 써서 직접 그린다. 세로로 먼저 움직이면 스크롤에 양보한다. 화면 낭독기는 같은 동작을 사용자 지정 동작으로 받는다.
 * iOS 18+는 ScrollView 안의 SwiftUI DragGesture가 스크롤에 취소돼 줄이 안 움직였다(UI 테스트로 확인) → UIKit 끌기 인식기([HorizontalPan])를 쓴다.
 */
struct SwipeReservationRow: View {
    let r: Reservation
    let today: Date
    let reservations: Reservations
    @Binding var openId: String?
    let onEdit: (Reservation) -> Void

    @State private var offset: CGFloat = 0
    @State private var dragStart: CGFloat?
    @State private var pastHalf = false

    private static let actionWidth: CGFloat = 68
    private static let gap: CGFloat = 8
    /** 버튼 둘 + 사이 간격 + 카드와의 간격. */
    private static let reveal = actionWidth * 2 + gap * 2
    private static let settle = Animation.spring(response: 0.35, dampingFraction: 0.85)
    private static let danger = Color(hex: 0xE5484D)
    private static let dangerTint = Color(hex: 0xFDECEC)

    private var progress: CGFloat { min(max(-offset / Self.reveal, 0), 1) }

    var body: some View {
        ReservationRow(r: r, today: today, reservations: reservations) {
            if openId == r.id || offset < 0 { close() } else { onEdit(r) }
        }
        .offset(x: offset)
        .frame(maxWidth: .infinity)
        // 밀었을 때만 그린다(닫힌 카드 뒤로 비치지 않게). 배경이라 카드 높이를 그대로 따른다
        .background(alignment: .trailing) {
            if progress > 0 {
                HStack(spacing: Self.gap) {
                    action("수정", "pencil", tint: .brand, background: .brandTint) {
                        close()
                        onEdit(r)
                    }
                    action("삭제", "trash", tint: Self.danger, background: Self.dangerTint) {
                        openId = nil
                        withAnimation(Self.settle) { reservations.delete(r.id) }
                    }
                }
                .opacity(progress)
                .scaleEffect(0.6 + 0.4 * progress, anchor: .trailing)
            }
        }
        .modifier(SwipeGesture(allowRight: { openId == r.id || offset < 0 }, onChange: dragChanged, onEnd: dragEnded))
        .onChange(of: openId) { _, now in
            if now != r.id && offset != 0 { withAnimation(Self.settle) { offset = 0 } }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: pastHalf) { _, now in now }
        .accessibilityAction(named: "수정") { onEdit(r) }
        .accessibilityAction(named: "삭제") { reservations.delete(r.id) }
    }

    /** 끌기 시작 뒤 가로로 움직인 거리(시작점 기준). 처음 불릴 때 지금 자리를 기준으로 삼고 이 줄을 연 줄로 둔다(다른 줄은 닫힘). */
    private func dragChanged(_ dx: CGFloat) {
        if dragStart == nil { dragStart = offset; openId = r.id }
        offset = min(0, max(-Self.reveal, (dragStart ?? 0) + dx))
        pastHalf = offset < -Self.reveal / 2
    }

    /** 손을 뗐을 때: 반 넘게 밀었거나 왼쪽으로 빠르게 튕겼으면 열어 둔다. */
    private func dragEnded(_ velocity: CGFloat) {
        defer { dragStart = nil; pastHalf = false }
        let keep = offset < -Self.reveal / 2 || velocity < -600
        withAnimation(Self.settle) { offset = keep ? -Self.reveal : 0 }
        if keep { openId = r.id } else if openId == r.id { openId = nil }
    }

    private func close() {
        if openId == r.id { openId = nil }
        withAnimation(Self.settle) { offset = 0 }
    }

    private func action(_ label: String, _ symbol: String, tint: Color, background: Color, onTap: @escaping () -> Void) -> some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                Text(label).font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(tint)
            .frame(width: Self.actionWidth)
            .frame(maxHeight: .infinity)
            .background(background, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

/** 예약 목록 한 줄(홈·전체 목록). 누르면 고치기, 스위치로 켜고 끄기. 끈 예약은 글자만 흐리게(스위치는 그대로: 쓸 수 없는 항목처럼 보이지 않게). */
struct ReservationRow: View {
    let r: Reservation
    let today: Date
    let reservations: Reservations
    let onTap: () -> Void

    var body: some View {
        let dim = r.enabled ? 1.0 : 0.5
        HStack(spacing: 0) {
            Button(action: onTap) {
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

/** 줄을 가로로 끄는 동작. iOS 18+는 UIKit 인식기, iOS 17은 SwiftUI DragGesture(그때는 스크롤에 취소되지 않았다). */
private struct SwipeGesture: ViewModifier {
    /** 오른쪽으로 끄는 것을 받을지(열린 줄을 닫을 때만: 닫힌 줄에서는 화면 왼쪽 끝 "뒤로" 밀기에 양보). */
    let allowRight: () -> Bool
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat) -> Void
    @State private var horizontal: Bool?

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.gesture(HorizontalPan(allowRight: allowRight, onChange: onChange, onEnd: onEnd))
        } else {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { v in
                        // 처음 움직인 방향으로 정한다: 세로면 스크롤에 맡긴다
                        if horizontal == nil {
                            horizontal = abs(v.translation.width) > abs(v.translation.height) && (v.translation.width < 0 || allowRight())
                        }
                        if horizontal == true { onChange(v.translation.width) }
                    }
                    .onEnded { v in
                        if horizontal == true { onEnd(v.velocity.width) }
                        horizontal = nil
                    }
            )
        }
    }
}

/**
 * 가로로 먼저 움직일 때만 시작하는 끌기 인식기. 세로면 시작하지 않고 바로 포기해 스크롤이 이어받는다.
 * 스크롤 쪽 끌기는 이 인식기가 포기할 때까지 기다리게 해서 둘이 같은 움직임을 두고 다투지 않게 한다.
 */
@available(iOS 18.0, *)
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let allowRight: () -> Bool
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(allowRight: allowRight) }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.allowRight = allowRight
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: onChange(recognizer.translation(in: recognizer.view).x)
        case .ended, .cancelled, .failed: onEnd(recognizer.velocity(in: recognizer.view).x)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var allowRight: () -> Bool
        init(allowRight: @escaping () -> Bool) { self.allowRight = allowRight }

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y) && (v.x < 0 || allowRight())
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other.view is UIScrollView
        }
    }
}
