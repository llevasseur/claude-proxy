import NotchCore
import SwiftUI

/// Lets a control deep in the panel hold it open while a popover it owns is showing.
struct PanelHoldKey: EnvironmentKey {
    static let defaultValue = PanelHold(set: { _ in })
}

struct PanelHold {
    let set: (Bool) -> Void
}

extension EnvironmentValues {
    var panelHold: PanelHold {
        get { self[PanelHoldKey.self] }
        set { self[PanelHoldKey.self] = newValue }
    }
}

struct CostSection: View {
    let cost: CostSummary?
    let isLoading: Bool
    let error: String?
    @Binding var range: CostRange

    /// Only dims once a fetch has taken longer than 200ms, so quick answers never flash.
    @State private var slow = false

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 0) {
                totals
                    .opacity(slow ? 0.5 : 1)
                    .animation(.easeOut(duration: 0.2), value: slow)
            }
            .frame(width: 290, alignment: .leading)

            VStack(alignment: .trailing, spacing: 8) {
                RangePicker(range: $range)
                if case let .custom(from, to) = range {
                    DateRangeFields(from: from, to: to) { range = $0 }
                }
                detail
                    .opacity(slow ? 0.5 : 1)
                    .animation(.easeOut(duration: 0.2), value: slow)
            }
            .frame(maxWidth: .infinity, alignment: .topTrailing)
        }
        .task(id: isLoading) {
            guard isLoading else {
                slow = false
                return
            }
            try? await Task.sleep(nanoseconds: Theme.Motion.loadingDimDelay)
            if !Task.isCancelled { slow = true }
        }
    }

    @ViewBuilder private var totals: some View {
        let total = cost?.cost.total
        Text(total.map(Numbers.usd) ?? "—")
            .font(Theme.numerals(34))
            .foregroundStyle(total == nil ? Theme.faint : Theme.text)
            .contentTransition(.numericText(value: total ?? 0))
            .animation(.snappy(duration: 0.35), value: total)

        if let error, cost == nil || !isLoading {
            Text(error)
                .font(Theme.small)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .padding(.top, 2)
        } else if let cost {
            Text(subline(cost))
                .font(Theme.small.monospacedDigit())
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .padding(.top, 2)
            // The total leaves these out, so it must not pass for complete.
            if cost.unpricedRequests > 0 {
                Text("\(Numbers.integer(Double(cost.unpricedRequests))) unpriced, not in the total")
                    .font(Theme.tiny.monospacedDigit())
                    .foregroundStyle(Theme.faint)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
        }

        if let cost, cost.cost.total > 0 {
            BreakdownBar(cost: cost.cost)
                .padding(.top, 10)
        }
    }

    @ViewBuilder private var detail: some View {
        if let cost {
            if cost.days.count > 1 {
                DailyBars(days: cost.days)
            } else {
                ModelList(models: cost.models)
            }
        }
    }

    private func subline(_ c: CostSummary) -> String {
        let requests = "\(Numbers.integer(Double(c.requests))) request\(c.requests == 1 ? "" : "s")"
        return [
            requests,
            "\(Numbers.compact(c.realInputTokens)) in",
            "\(Numbers.compact(c.outputTokens)) out",
            "\(Int((c.cacheHitRatio * 100).rounded()))% cached",
        ].joined(separator: " · ")
    }
}

// MARK: - Range control

private enum RangeChoice: CaseIterable, Identifiable {
    case today, week, month, custom
    var id: Self { self }

    var title: String {
        switch self {
        case .today: "Today"
        case .week: "7D"
        case .month: "30D"
        case .custom: "Custom"
        }
    }

    init(_ range: CostRange) {
        switch range {
        case .today: self = .today
        case .last(days: 7): self = .week
        case .last(days: 30): self = .month
        default: self = .custom
        }
    }
}

private struct RangePicker: View {
    @Binding var range: CostRange
    @Namespace private var ns

    var body: some View {
        let selected = RangeChoice(range)
        HStack(spacing: 0) {
            ForEach(RangeChoice.allCases) { choice in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { select(choice) }
                } label: {
                    Text(choice.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(choice == selected ? Theme.text : Theme.muted)
                        .padding(.horizontal, 12)
                        .frame(height: 24)
                        .background {
                            if choice == selected {
                                Capsule().fill(Color.white.opacity(0.14)).matchedGeometryEffect(id: "selection", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(Capsule().fill(Theme.well))
    }

    private func select(_ choice: RangeChoice) {
        switch choice {
        case .today: range = .today
        case .week: range = .last(days: 7)
        case .month: range = .last(days: 30)
        case .custom:
            if case .custom = range { return }
            let today = DayKey.today(now: Date())
            range = .custom(from: DayKey.shift(today, by: -6) ?? today, to: today)
        }
    }
}

// MARK: - Custom dates

private struct DateRangeFields: View {
    let from: String
    let to: String
    let onChange: (CostRange) -> Void

    /// The longest custom range the server is asked for, both ends inclusive.
    static let maxSpanDays = 365

    var body: some View {
        HStack(spacing: 6) {
            DayField(key: from) { set(from: $0, to: to, moved: .from) }
            Text("→").font(Theme.small).foregroundStyle(Theme.faint)
            DayField(key: to) { set(from: from, to: $0, moved: .to) }
        }
    }

    private enum End { case from, to }

    /// `to` never passes today, `from` never passes `to`, and the span stays within 365
    /// days by dragging the other end along.
    private func set(from: String, to: String, moved: End) {
        let today = DayKey.today(now: Date())
        var f = from
        var t = min(to, today)
        if f > t {
            if moved == .from { t = min(f, today) }
            f = min(f, t)
        }
        if let span = DayKey.distance(from: f, to: t), span > Self.maxSpanDays - 1 {
            if moved == .from {
                t = DayKey.shift(f, by: Self.maxSpanDays - 1) ?? t
            } else {
                f = DayKey.shift(t, by: -(Self.maxSpanDays - 1)) ?? f
            }
        }
        onChange(.custom(from: f, to: t))
    }
}

private enum DayDate {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = DayKey.reportTimeZone
        return c
    }

    static func date(_ key: String) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? Date()
    }

    static func key(_ date: Date) -> String { DayKey.today(now: date) }
}

private struct DayField: View {
    let key: String
    let onPick: (String) -> Void

    @Environment(\.panelHold) private var hold
    @State private var open = false

    var body: some View {
        Button { open.toggle() } label: {
            Text(key)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(open ? Theme.text : Theme.muted)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.well))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(Theme.hairline))
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open, arrowEdge: .bottom) {
            DatePicker(
                "",
                selection: Binding(
                    get: { DayDate.date(key) },
                    set: { picked in
                        onPick(DayDate.key(picked))
                        open = false
                    }
                ),
                in: ...DayDate.date(DayKey.today(now: Date())),
                displayedComponents: .date
            )
            .datePickerStyle(.graphical)
            .labelsHidden()
            .environment(\.timeZone, DayKey.reportTimeZone)
            .padding(12)
        }
        .onChange(of: open) { _, isOpen in hold.set(isOpen) }
        // Removed with its popover still open (a range switch can do that): release the hold,
        // or the panel can never collapse and its whole window keeps taking clicks.
        .onDisappear { if open { hold.set(false) } }
    }
}

// MARK: - Breakdown

private struct BreakdownBar: View {
    let cost: CostBreakdown

    private var parts: [(String, Double, Color)] {
        [
            ("in", cost.input, Theme.costInput),
            ("out", cost.output, Theme.costOutput),
            ("write", cost.cacheWrite, Theme.costCacheWrite),
            ("read", cost.cacheRead, Theme.costCacheRead),
        ].filter { $0.0 != "write" || $0.1 > 0 }  // GPT reports no cache writes
    }

    var body: some View {
        let sum = max(parts.reduce(0) { $0 + $1.1 }, 0.000_001)
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                HStack(spacing: 1) {
                    ForEach(parts, id: \.0) { part in
                        Rectangle()
                            .fill(part.2)
                            .frame(width: max(0, (geo.size.width - 3) * part.1 / sum))
                    }
                }
            }
            .frame(height: 4)
            .clipShape(Capsule())

            HStack(spacing: 10) {
                ForEach(parts, id: \.0) { part in
                    HStack(spacing: 4) {
                        Circle().fill(part.2).frame(width: 5, height: 5)
                        Text(part.0).foregroundStyle(Theme.muted)
                        Text(part.1 >= 10 ? "$\(Numbers.integer(part.1))" : Numbers.usd(part.1))
                            .foregroundStyle(Theme.faint)
                    }
                }
            }
            .font(Theme.tiny.monospacedDigit())
            .lineLimit(1)
        }
    }
}

// MARK: - Daily bars

private struct DailyBars: View {
    let days: [DayCost]
    @State private var hover: Int?

    var body: some View {
        let peak = days.map(\.total).max() ?? 0
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                let width = geo.size.width
                let gap: CGFloat = days.count > 40 ? 0.5 : (days.count > 14 ? 1.5 : 3)
                let barW = max(0.5, (width - gap * CGFloat(days.count - 1)) / CGFloat(days.count))
                Canvas { ctx, size in
                    for (i, day) in days.enumerated() {
                        let x = CGFloat(i) * (barW + gap)
                        let h = peak > 0 ? max(day.total > 0 ? 2 : 1, size.height * day.total / peak) : 1
                        let rect = CGRect(x: x, y: size.height - h, width: barW, height: h)
                        let color: Color =
                            hover == i ? Theme.signal
                            : day.total == 0 ? Color.white.opacity(0.10)
                            : i == days.count - 1 ? Color.white.opacity(0.62)
                            : Color.white.opacity(0.30)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: min(2, barW / 2)), with: .color(color))
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case let .active(p):
                        let i = Int(p.x / (barW + gap))
                        hover = days.indices.contains(i) ? i : nil
                    case .ended:
                        hover = nil
                    }
                }
            }
            .frame(height: Theme.Panel.chartHeight)

            // Range ends at the edges; the hovered day, or the peak, between them.
            HStack(spacing: 8) {
                Text(DayKey.shortLabel(days.first?.date ?? "")).foregroundStyle(Theme.faint)
                Spacer(minLength: 0)
                if let i = hover, days.indices.contains(i) {
                    let d = days[i]
                    Text("\(DayKey.shortLabel(d.date)) · \(Numbers.usd(d.total)) · \(Numbers.integer(Double(d.requests))) req")
                        .foregroundStyle(Theme.text)
                } else {
                    Text("peak \(Numbers.usd(peak))").foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Text(DayKey.shortLabel(days.last?.date ?? "")).foregroundStyle(Theme.faint)
            }
            .font(Theme.tiny.monospacedDigit())
            .lineLimit(1)
        }
    }
}

private struct ModelList: View {
    let models: [(id: String, requests: Int)]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("By model").font(Theme.tiny).foregroundStyle(Theme.muted)
            ForEach(Array(models.prefix(4).enumerated()), id: \.offset) { _, m in
                HStack {
                    Text(m.id.replacingOccurrences(of: "claude-", with: ""))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Text(Numbers.integer(Double(m.requests)))
                        .foregroundStyle(Theme.muted)
                }
                .font(Theme.small.monospacedDigit())
            }
        }
    }
}
