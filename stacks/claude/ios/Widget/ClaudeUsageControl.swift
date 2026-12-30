import SwiftUI
import WidgetKit

/// The Control Center button: percent left for the window closest to its limit. iOS draws only
/// an icon and text here, and only the icon at the smallest size.
@available(iOS 18, *)
struct ClaudeUsageControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "ClaudeUsageControl", provider: ControlProvider()) { control in
            ControlWidgetButton(action: OpenClaudeUsage()) {
                Label {
                    Text(control.title)
                    if let readAt = control.readAt { Text(readAt) }
                } icon: {
                    Image(systemName: "fuelpump.fill")
                }
            }
        }
        .displayName("Claude Usage")
        .description("How much is left of the Claude limit you are closest to. Tap to open the app.")
    }
}

@available(iOS 18, *)
struct ControlProvider: ControlValueProvider {
    /// For the gallery, where a made-up percentage could pass for a real one.
    let previewValue = ReadingText.Control(title: "Claude left", readAt: nil)

    func currentValue() async -> ReadingText.Control {
        let readings = await ReadingStore.shared?.load().readings ?? .empty
        return ReadingText(readings: readings, now: .now).control
    }
}
