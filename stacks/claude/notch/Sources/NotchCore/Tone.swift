import SwiftUI

/// Pace → colour. Tone tracks the pace, not the fill level.
public enum Tone: Sendable {
    case good, signal, warn, bad

    public init(_ status: PaceStatus) {
        switch status {
        case .safe: self = .good
        case .onPace: self = .signal
        case .aggressive: self = .warn
        case .exhausted: self = .bad
        }
    }

    public var color: Color {
        switch self {
        case .good: Color(hex: 0x71D195)
        case .signal: Color(hex: 0x4CC6B0)
        case .warn: Color(hex: 0xE8AB5E)
        case .bad: Color(hex: 0xF0788C)
        }
    }
}

extension Color {
    public init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
