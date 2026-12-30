//
//  PatternIndexHome.swift
//  Hantam
//
//  새 짜임의 첫 화면 — 내 도안 목록 하나. 도안 종이 묶음의 차례처럼 한 줄에 도안 하나.
//  설정 ▸ 앞으로 만들 기능 ▸ 새 디자인 미리 써 보기(`design.new`)를 켰을 때만 보인다.
//  지금 화면은 CreatorContentView 의 `HomeScreenView`(+ HantamHomeSections.swift) 그대로다.
//
//  홍실 색은 누를 수 있는 것에만 쓴다.
//

import SwiftUI
import LeeoKit

struct PatternIndexHome: View {
    @ObservedObject private var store = PatternStore.shared

    let onNew: () -> Void
    let onOpen: (BeadPattern) -> Void
    let onSettings: () -> Void
    // 픽셀 아트 도구 — 첫 화면의 카드 네 장이 더 보기 메뉴로 옮겨 왔다.
    let onPixelate: () -> Void
    let onFollowAlong: () -> Void
    let onFreeDrawing: () -> Void
    let onImport: () -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.patterns) { pattern in
                    Button { onOpen(pattern) } label: { PatternIndexRow(pattern: pattern) }
                        .accessibilityInputLabels([Text(pattern.title)])
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { store.delete(pattern) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
            }
            .listStyle(.plain)
            .overlay {
                if store.patterns.isEmpty {
                    ContentUnavailableView {
                        Label("Turn a photo into a pattern", systemImage: "square.grid.3x3")
                    } actions: {
                        Button(action: onNew) { Text("Choose a photo") }
                    }
                }
            }
            .navigationTitle(Text("My patterns"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: onNew) { Label("New pattern", systemImage: "plus") }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Section("Pixel art tools") {
                            Button(action: onPixelate) { Label("Pixelate Photo", systemImage: "camera") }
                            Button(action: onFollowAlong) { Label("Follow Along", systemImage: "paintbrush") }
                            Button(action: onFreeDrawing) { Label("Free Drawing", systemImage: "pencil") }
                            Button(action: onImport) { Label("Import", systemImage: "square.and.arrow.down") }
                        }
                        Button(action: onSettings) { Label("Settings", systemImage: "gearshape") }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel(Text("More"))
                }
            }
        }
        .tint(.hantamAccent)
    }
}

/// 목록 한 줄 — 모눈 종이 조각 같은 작은 그림, 이름, 재료와 칸 수.
private struct PatternIndexRow: View {
    let pattern: BeadPattern
    @State private var image: UIImage?
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 56

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Rectangle().fill(Color.white)
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fit).padding(4)
                        .transition(.leeoBlur)
                }
            }
            .animation(.easeOut(duration: 0.35), value: image != nil)
            .frame(width: side, height: side)
            .overlay(Rectangle().stroke(Color(.separator), lineWidth: 1))
            .accessibilityHidden(true)
            // 도안은 그림이라 아랍어에서도 뒤집지 않는다.
            .environment(\.layoutDirection, .leftToRight)

            VStack(alignment: .leading, spacing: 3) {
                Text(pattern.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text(verbatim: "\(pattern.material.brandName) · \(pattern.width)×\(pattern.height)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .task(id: pattern) {
            let p = pattern
            let cell = max(2, (224 / CGFloat(p.longestSide)).rounded())
            image = await Task.detached { PatternRenderer.image(for: p, cell: cell, style: .preview, showGrid: false) }.value
        }
        .accessibilityElement(children: .combine)
    }
}
