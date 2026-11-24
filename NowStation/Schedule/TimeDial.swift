import SwiftUI

/**
 * 나갈 시각 고르기: 입체 순환선 시계판(개발자가 3안 중 고름, Android와 같은 모양). "시 → 분" 순서이고
 * 숫자 둘레를 순환선으로, 고른 칸을 열차(파란 공)로 그린다. 5분 단위만 받는다(개발자 결정).
 */
struct TimeDialCard: View {
    let initial: Int
    let onCancel: () -> Void
    let onConfirm: (Int) -> Void

    @State private var hour: Int
    @State private var minute: Int
    @State private var pickingHour = true

    init(initial: Int, onCancel: @escaping () -> Void, onConfirm: @escaping (Int) -> Void) {
        self.initial = initial
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        _hour = State(initialValue: initial / 60)
        _minute = State(initialValue: initial % 60 / 5 * 5)
    }

    private var pm: Bool { hour >= 12 }

    var body: some View {
        VStack(spacing: 18) {
            Text("나갈 시각").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.muted)
            dial
            AmPmSwitch(pm: pm) { toPm in if toPm != pm { hour = (hour + 12) % 24 } }
            Text(pickingHour ? "시를 고르면 분으로 넘어가요" : "가운데 시를 누르면 다시 고칠 수 있어요")
                .font(.system(size: 13)).foregroundStyle(Color.muted)
            HStack {
                Spacer()
                Button("취소", action: onCancel).font(.system(size: 15, weight: .bold)).padding(.horizontal, 12).frame(minHeight: 44)
                Button("확인") { onConfirm(hour * 60 + minute) }.font(.system(size: 15, weight: .bold)).padding(.horizontal, 12).frame(minHeight: 44)
            }
            .tint(Color.brand)
        }
        .padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 8)
        .background(Color(hex: 0xF7F9FD), in: RoundedRectangle(cornerRadius: 28))
        .shadow(color: .black.opacity(0.3), radius: 24, y: 12)
    }

    private var dial: some View {
        let selected = pickingHour ? hour % 12 : (minute % 5 == 0 ? minute / 5 : -1)
        let sweep = pickingHour ? Double(hour % 12) * 30 : Double(minute) * 6
        return ZStack {
            // 솟은 원판
            Circle()
                .fill(LinearGradient(colors: [.white, Color(hex: 0xE2E8F2)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: Color.brand.opacity(0.2), radius: 16, y: 10)
            // 안쪽 판은 살짝 파인 것처럼: 가장자리가 어둡게
            Circle()
                .fill(RadialGradient(stops: [.init(color: Color(hex: 0xEAEFF7), location: 0.8), .init(color: Color(hex: 0xD9E0EC), location: 1)], center: .center, startRadius: 0, endRadius: 126))
                .frame(width: 252, height: 252)
            // 순환선: 12시 방향에서 고른 칸까지 지나온 구간만 파랗게
            Circle().stroke(Color(hex: 0xD5DCE8), lineWidth: 6).frame(width: 192, height: 192)
            Circle().trim(from: 0, to: sweep / 360).stroke(Color.brand, style: StrokeStyle(lineWidth: 6, lineCap: .butt))
                .rotationEffect(.degrees(-90)).frame(width: 192, height: 192)
            ForEach(0..<12, id: \.self) { k in
                let a = Double(k) * .pi / 6
                let label = pickingHour ? String(k == 0 ? 12 : k) : String(format: "%02d", k * 5)
                Slot(label: label, selected: k == selected)
                    .position(x: 140 + 96 * sin(a), y: 140 - 96 * cos(a))
                    .onTapGesture {
                        if pickingHour {
                            hour = k + (pm ? 12 : 0)
                            pickingHour = false
                        } else {
                            minute = k * 5
                        }
                    }
                    .accessibilityElement()
                    .accessibilityLabel(pickingHour ? "\(label)시" : "\(label)분")
                    .accessibilityAddTraits(.isButton)
            }
            hub
        }
        .frame(width: 280, height: 280)
    }

    /** 가운데 노브: 고른 시각, 시·분을 눌러 그쪽을 다시 고른다. */
    private var hub: some View {
        VStack(spacing: 0) {
            Text(pm ? "오후" : "오전").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.muted)
            HStack(spacing: 0) {
                Text("\(hour % 12 == 0 ? 12 : hour % 12)").foregroundStyle(pickingHour ? Color.brand : Color.ink)
                    .onTapGesture { pickingHour = true }
                    .accessibilityLabel("시 고르기").accessibilityAddTraits(.isButton)
                Text(":").foregroundStyle(Color(hex: 0x8A93A6))
                Text(String(format: "%02d", minute)).foregroundStyle(pickingHour ? Color.ink : Color.brand)
                    .onTapGesture { pickingHour = false }
                    .accessibilityLabel("분 고르기").accessibilityAddTraits(.isButton)
            }
            .font(.system(size: 30, weight: .black)).monospacedDigit()
        }
        .frame(width: 110, height: 110)
        .background(Lit(colors: [.white, Color(hex: 0xEEF2F8), Color(hex: 0xCDD5E3)], stops: [0, 0.55, 1]))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 8)
    }
}

/** 왼쪽 위에서 빛을 받은 공(입체감). */
private struct Lit: View {
    let colors: [Color]
    let stops: [CGFloat]
    var body: some View {
        GeometryReader { g in
            Circle().fill(RadialGradient(
                stops: zip(colors, stops).map { .init(color: $0, location: $1) },
                center: UnitPoint(x: 0.35, y: 0.28), startRadius: 0, endRadius: g.size.width * 0.8))
        }
    }
}

private struct Slot: View {
    let label: String
    let selected: Bool

    var body: some View {
        ZStack {
            if selected {
                // 고른 칸 = 열차: 빛 받은 파란 공
                Text(label).font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Lit(colors: [Color(hex: 0x7C9BF5), Color(hex: 0x2F5DE0), Color(hex: 0x1238A8)], stops: [0, 0.45, 1]))
                    .shadow(color: Color.brand.opacity(0.45), radius: 7, y: 6)
            } else {
                Text(label).font(.system(size: 14, weight: .bold)).foregroundStyle(Color(hex: 0x2A3348))
                    .frame(width: 32, height: 32)
                    .background(Lit(colors: [.white, Color(hex: 0xF1F4F9), Color(hex: 0xDCE2EC)], stops: [0, 0.6, 1]))
                    .shadow(color: .black.opacity(0.16), radius: 3, y: 3)
            }
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }
}

/** 파인 홈 안에서 고른 쪽만 솟아오르는 오전/오후. */
private struct AmPmSwitch: View {
    let pm: Bool
    let onChange: (Bool) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach([false, true], id: \.self) { value in
                let on = pm == value
                Button { onChange(value) } label: {
                    Text(value ? "오후" : "오전").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(on ? Color.brand : Color.muted)
                        .frame(width: 88, height: 40)
                        .background {
                            if on { RoundedRectangle(cornerRadius: 12).fill(.white).shadow(color: .black.opacity(0.15), radius: 4, y: 3) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color(hex: 0xE6EBF3), in: RoundedRectangle(cornerRadius: 16))
    }
}
