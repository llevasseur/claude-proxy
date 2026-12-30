import SwiftUI
import WidgetKit

/// The Control Center button: a small dial and percent left for the 5-hour window. iOS draws only
/// a symbol and text here, and only the symbol at the smallest size.
@available(iOS 18, *)
struct ClaudeUsageControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "ClaudeUsageControl", provider: ControlProvider()) { control in
            ControlWidgetButton(action: OpenClaudeUsage()) {
                Label {
                    Text(control.title)
                    if let readAt = control.readAt { Text(readAt) }
                } icon: {
                    Image(control.icon)
                }
            }
        }
        .displayName("Claude Usage")
        .description("How much is left of Claude's 5-hour limit. Tap to open the app.")
    }
}

@available(iOS 18, *)
struct ControlProvider: ControlValueProvider {
    /// For the gallery, where a made-up percentage or needle could pass for a real one.
    let previewValue = ReadingText.Control(title: "Claude 5h left")

    func currentValue() async -> ReadingText.Control {
        let readings = await ReadingStore.shared?.load().readings ?? .empty
        return ReadingText(readings: readings, now: .now).control
    }
}
