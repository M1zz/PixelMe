//
//  MakingRow.swift
//  Hantam
//
//  도안 화면의 줄 세기. 한 줄을 놓을 때마다 누르면 위젯에도 진행률이 보인다 (→ Making.swift).
//

import SwiftUI
import WidgetKit
import LeeoKit

struct MakingRow: View {
    let pattern: BeadPattern
    @State private var done = 0
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Stepper(value: Binding(get: { done }, set: change), in: 0...pattern.height) {
                Text("Row \(done) of \(pattern.height)")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(Color.hantamInk)
                    .leeoRolling(done)
            }
            ProgressView(value: Double(done), total: Double(max(1, pattern.height)))
                .tint(.hantamAccent)
                // 슬로 모션: 마지막 줄에 닿는 순간에만 막대가 천천히 끝까지 찬다.
                .animation(done == pattern.height ? .leeoSlowFinish : nil, value: done)
                .accessibilityHidden(true)
        }
        .onAppear { done = MakingStore.shared.done(pattern.id) }
        // 위젯에서 더한 줄
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { done = MakingStore.shared.done(pattern.id) }
        }
    }

    private func change(_ rows: Int) {
        let isNew = MakingStore.shared.current?.id != pattern.id
        done = rows
        MakingStore.shared.set(Making(id: pattern.id, title: pattern.title, rows: pattern.height, done: rows))
        if isNew, let url = MakingStore.pictureURL {
            let cell = max(2, (300 / CGFloat(pattern.longestSide)).rounded())
            try? PatternRenderer.image(for: pattern, cell: cell, style: .preview, showGrid: false).pngData()?.write(to: url, options: .atomic)
        }
        WidgetCenter.shared.reloadTimelines(ofKind: "RowWidget")
    }
}
