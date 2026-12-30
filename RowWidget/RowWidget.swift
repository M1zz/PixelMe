//
//  RowWidget.swift
//
//  홈 · 잠금 화면: 만드는 도안이 몇 줄까지 왔는지. 단추를 누르면 앱을 열지 않고 한 줄을 더한다. 무료.
//

import AppIntents
import SwiftUI
import WidgetKit

struct RowEntry: TimelineEntry {
    let date: Date
    let making: Making?
    var picture: UIImage?
}

struct RowProvider: TimelineProvider {
    private var entry: RowEntry {
        RowEntry(date: .now, making: MakingStore.shared.current,
                 picture: MakingStore.pictureURL.flatMap { UIImage(contentsOfFile: $0.path) })
    }

    func placeholder(in context: Context) -> RowEntry { RowEntry(date: .now, making: nil) }
    func getSnapshot(in context: Context, completion: @escaping (RowEntry) -> Void) { completion(entry) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<RowEntry>) -> Void) {
        completion(Timeline(entries: [entry], policy: .never))
    }
}

struct RowWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: RowEntry

    /// 앱의 ThreadRed 와 같은 실 빨강.
    private var tint: Color { scheme == .dark ? Color(red: 1, green: 0.478, blue: 0.431) : Color(red: 0.761, green: 0.227, blue: 0.2) }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .containerBackground(.background, for: .widget)
            .widgetURL(entry.making.flatMap { URL(string: "com.leeo.pixelme://pattern/\($0.id.uuidString)") })
    }

    @ViewBuilder private var content: some View {
        if let making = entry.making {
            switch family {
            case .accessoryCircular:
                Gauge(value: making.fraction) { Image(systemName: "square.grid.3x3.fill") } currentValueLabel: { Text(verbatim: "\(making.done)") }
                    .gaugeStyle(.accessoryCircularCapacity)
                    .accessibilityLabel(Text("Row \(making.done) of \(making.rows)"))
            case .systemMedium:
                HStack(spacing: 16) {
                    if let picture = entry.picture {
                        Image(uiImage: picture).resizable().scaledToFit().clipShape(.rect(cornerRadius: 8)).accessibilityHidden(true)
                    }
                    progress(making)
                }
            default:
                progress(making)
            }
        } else if family == .accessoryCircular {
            Image(systemName: "square.grid.3x3.fill").accessibilityLabel(Text("Pattern progress"))
        } else {
            Text("Open a pattern and count rows as you go")
                .font(.body.weight(.semibold))
        }
    }

    private func progress(_ making: Making) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(making.title).font(.body).foregroundStyle(.secondary).lineLimit(1)
            Text("Row \(making.done) of \(making.rows)").font(.headline).monospacedDigit().lineLimit(2).minimumScaleFactor(0.7)
            ProgressView(value: making.fraction).tint(tint).accessibilityHidden(true)
            Spacer(minLength: 0)
            if making.isFinished {
                Label("All rows done", systemImage: "checkmark.circle.fill").font(.body.weight(.semibold)).foregroundStyle(tint)
                    .lineLimit(2)
            } else {
                Button(intent: FinishRowIntent()) {
                    // 글이 긴 언어에서는 체크 그림을 빼고 글만 보인다.
                    ViewThatFits(in: .horizontal) {
                        Label("Row done", systemImage: "checkmark")
                        Text("Row done")
                    }
                    .font(.body.weight(.semibold)).lineLimit(1).frame(maxWidth: .infinity)
                }
                .tint(tint)
            }
        }
    }
}

@main
struct RowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "RowWidget", provider: RowProvider()) { RowWidgetView(entry: $0) }
            .configurationDisplayName("Pattern progress")
            .description("See how many rows you’ve finished and check one off without opening the app.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}
