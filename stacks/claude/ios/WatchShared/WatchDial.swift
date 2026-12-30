import NotchCore
import SwiftUI

/// Notch's dial at watch size. Without a current reading it is the bare arc.
struct WatchDial: View {
    let dial: WatchText.Dial
    let width: CGFloat
    /// Nil keeps the needle still, as in a widget. Otherwise it sweeps up from E when this turns true.
    var isOpen: Bool?
    var index = 0

    var body: some View {
        // E, F and the fuel pump would be too small to read at Notch's own proportions.
        let marksScale: CGFloat = width < 90 ? 1.7 : 1.2
        Group {
            if let meter = dial.meter, let isOpen {
                FuelDial(
                    left: MeterText.left(meter), projectedLeft: MeterText.projectedLeft(meter),
                    low: MeterText.isLow(meter), tone: dial.color, marksScale: marksScale, isOpen: isOpen,
                    index: index, parkDelay: 0)
            } else if let meter = dial.meter {
                DialFace(
                    left: MeterText.left(meter), projectedLeft: MeterText.projectedLeft(meter),
                    low: MeterText.isLow(meter), tone: dial.color, marksScale: marksScale)
            } else {
                MiniGauge(left: nil, color: .white, track: .white.opacity(0.25))
            }
        }
        .frame(width: width, height: width * 0.68)
        .accessibilityHidden(true)
    }
}

extension WatchText.Dial {
    /// Notch's pace color while the reading is current, gray once it is old.
    var color: Color { meter.map { Tone($0.pace.status).color } ?? .white.opacity(0.6) }

    var spoken: String { percent.map { "\(name), \($0) left" } ?? "\(name), no reading" }
}
