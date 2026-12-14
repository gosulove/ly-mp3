import SwiftUI

struct WaveformIndicatorView: View {
    let isPlaying: Bool
    var color: Color = .accentColor

    private let barCount = 4
    private let phases: [Double] = [0.0, 1.3, 2.6, 0.8]
    private let speeds: [Double] = [4.8, 6.2, 5.4, 7.0]

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.05, paused: !isPlaying)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.5) {
                ForEach(0..<barCount, id: \.self) { index in
                    let height = barHeight(for: index, at: elapsed)
                    Capsule()
                        .fill(color)
                        .frame(width: 3, height: height)
                        .animation(.easeInOut(duration: 0.18), value: isPlaying)
                }
            }
            .frame(width: 20, height: 18, alignment: .center)
        }
        .accessibilityHidden(true)
    }

    private func barHeight(for index: Int, at time: TimeInterval) -> CGFloat {
        guard isPlaying else {
            let restingHeights: [CGFloat] = [5, 9, 6, 4]
            return restingHeights[index % restingHeights.count]
        }
        let wave = (sin(time * speeds[index] + phases[index]) + 1.0) / 2.0
        return 4.0 + CGFloat(wave) * 13.0
    }
}
