import AppKit
import NotchCore
import SwiftUI

/// Every colour, size and spring the notch uses. Sizes sit on a 4pt grid.
enum Theme {
    // MARK: Colour

    static let black = Color.black
    static let good = Color(hex: 0x71D195)
    static let signal = Color(hex: 0x4CC6B0)
    static let warn = Color(hex: 0xE8AB5E)
    static let bad = Color(hex: 0xF0788C)

    static let text = Color.white.opacity(0.92)
    static let muted = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.32)
    static let hairline = Color.white.opacity(0.08)
    static let track = Color.white.opacity(0.14)
    static let hub = Color(white: 0.11)
    static let well = Color.white.opacity(0.06)
    static let idle = Color.white.opacity(0.70)

    /// The cost breakdown's four parts. Neutral on purpose: the tone colours mean pace.
    static let costInput = Color.white.opacity(0.88)
    static let costOutput = Color(hex: 0x4CC6B0)
    static let costCacheWrite = Color(hex: 0x9D8CF0)
    static let costCacheRead = Color.white.opacity(0.30)

    // MARK: Type

    static func numerals(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }

    static let label = Font.system(size: 11, weight: .semibold)
    static let labelTracking: CGFloat = 0.8
    static let body = Font.system(size: 12, weight: .regular)
    static let small = Font.system(size: 11, weight: .regular)
    static let tiny = Font.system(size: 10, weight: .medium)

    // MARK: Geometry

    enum Collapsed {
        /// Each ear's width beside the physical notch.
        static let ear: CGFloat = 42
        static let shoulder: CGFloat = 4
        static let bottomRadius: CGFloat = 10
        static let miniGauge: CGFloat = 18
        static let readout: CGFloat = 11
    }

    enum Panel {
        static let width: CGFloat = 640
        static let shoulder: CGFloat = 8
        static let bottomRadius: CGFloat = 28
        static let defaultHeight: CGFloat = 348
        /// The window is larger than the panel so the shadow has room.
        static let shadowMargin: CGFloat = 48
        static let maxHeight: CGFloat = 440
        static let padding: CGFloat = 24
        static let notchClearance: CGFloat = 16
        static let dialWidth: CGFloat = 124
        static let captionHeight: CGFloat = 30
        static let chartHeight: CGFloat = 52
    }

    /// Synthetic notch for screens without one.
    static let syntheticNotchWidth: CGFloat = 190

    // MARK: Motion

    enum Motion {
        static let expand = Animation.spring(response: 0.38, dampingFraction: 0.82)
        static let collapse = Animation.spring(response: 0.30, dampingFraction: 1.0)
        static let contentIn = Animation.easeOut(duration: 0.22).delay(0.06)
        static let contentOut = Animation.easeIn(duration: 0.10)
        static let needle = Animation.spring(response: 0.55, dampingFraction: 0.8)
        static let needleStagger: Double = 0.04
        static let needleDelay: Double = 0.08
        static let reduced = Animation.easeInOut(duration: 0.15)
        static let hoverIntent: TimeInterval = 0.06
        static let leaveGrace: TimeInterval = 0.30
        static let loadingDimDelay: UInt64 = 200_000_000
    }
}

/// Pace → colour. Tone tracks the pace, not the fill level.
enum Tone {
    case good, signal, warn, bad

    init(_ status: PaceStatus) {
        switch status {
        case .safe: self = .good
        case .onPace: self = .signal
        case .aggressive: self = .warn
        case .exhausted: self = .bad
        }
    }

    var color: Color {
        switch self {
        case .good: Theme.good
        case .signal: Theme.signal
        case .warn: Theme.warn
        case .bad: Theme.bad
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
