import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/** 출발 예약 카드: 나갈 시각까지 남은 시간(시스템이 줄여 줌) + 탑승 시작·예약 취소. */
struct ReservationLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ReservationActivityAttributes.self) { context in
            ReservationLockScreen(a: context.attributes, departure: context.state.departure, stale: context.isStale)
                .activityBackgroundTint(Color.white)
                .activitySystemActionForegroundColor(Color.brand)
        } dynamicIsland: { context in
            let a = context.attributes
            let departure = context.state.departure
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("출발 예약", systemImage: "alarm").font(.caption.weight(.bold)).foregroundStyle(Color(hex: 0x8FA9F5))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Countdown(departure: departure).font(.title3.weight(.heavy)).foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(a.timeText) 출발").font(.headline.weight(.bold)).foregroundStyle(.white)
                            Text("\(a.origin) → \(a.destination)").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Link(destination: ReservationActivityAttributes.startURL(a.reservationId)) {
                            Text("탑승 시작").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Color.brand, in: Capsule())
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "alarm").foregroundStyle(Color(hex: 0x8FA9F5))
            } compactTrailing: {
                Countdown(departure: departure).font(.caption.weight(.bold)).frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "alarm").foregroundStyle(Color(hex: 0x8FA9F5))
            }
        }
    }
}

/** 남은 시간을 시스템이 1초마다 줄여 그린다(앱이 깨어 있지 않아도). 0이 되면 멈춘다. */
private struct Countdown: View {
    let departure: Date
    var body: some View {
        Text(timerInterval: Date()...max(Date(), departure), countsDown: true, showsHours: true)
            .monospacedDigit().multilineTextAlignment(.trailing)
    }
}

private struct ReservationLockScreen: View {
    let a: ReservationActivityAttributes
    let departure: Date
    let stale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("출발 예약", systemImage: "alarm").font(.caption.weight(.bold)).foregroundStyle(Color.brand)
                    Text("\(a.timeText) 출발").font(.title3.weight(.black)).foregroundStyle(Color.ink)
                    HStack(spacing: 5) {
                        Text("\(a.origin) → \(a.destination)").font(.subheadline.weight(.semibold)).foregroundStyle(Color.muted)
                        ForEach(a.lines, id: \.self) { Circle().fill(Color.line($0)).frame(width: 7, height: 7) }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(stale ? "출발 시각" : "출발까지").font(.caption).foregroundStyle(Color.muted)
                    if stale {
                        Text("지금").font(.title2.weight(.heavy)).foregroundStyle(Color.brand)
                    } else {
                        Countdown(departure: departure).font(.title2.weight(.heavy)).foregroundStyle(Color.brand)
                    }
                }
            }
            HStack(spacing: 8) {
                Link(destination: ReservationActivityAttributes.startURL(a.reservationId)) {
                    Label("탑승 시작", systemImage: "tram.fill").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Color.brand, in: RoundedRectangle(cornerRadius: 12))
                }
                Button(intent: CloseReservationActivityIntent(reservationId: a.reservationId)) {
                    Text(a.repeats ? "닫기" : "예약 취소").font(.subheadline.weight(.bold)).foregroundStyle(Color(hex: 0x2A3348))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background(Color(hex: 0xEEF1F6), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
    }
}
