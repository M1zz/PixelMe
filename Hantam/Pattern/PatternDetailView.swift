//
//  PatternDetailView.swift
//  Hantam
//
//  도안 보기·고치기·내보내기. 칸을 눌러 색을 바꾸고, 색 목록에서 한 색을 통째로 바꾸고,
//  인쇄용 PDF · 이미지 · 구매 목록으로 내보낸다.
//

import SwiftUI
import LeeoKit

struct PatternDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.foldLayout) private var fold
    @ObservedObject private var subscription = SubscriptionManager.shared
    @ObservedObject private var store = PatternStore.shared

    @State private var pattern: BeadPattern
    @State private var style: PatternDisplayStyle = .preview
    @State private var chartImage: UIImage?
    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1
    @State private var isEditing = false
    @State private var brush: Int = 0
    @State private var undoStack: [[Int]] = []
    @State private var replacing: ReplaceTarget?
    @State private var paywallReason: PaywallReason?
    @State private var shareItems: ShareItems?
    @State private var showRename = false
    @State private var titleDraft = ""
    @State private var copiedList = false
    /// 방금 만든 도안인가. 그때만 응원 카드를 세운다.
    private let justCreated: Bool
    /// 띄운 화면이 아니라 홈 옆 판에 서 있는가(아이폰 듀오를 폈을 때). 그러면 닫을 것이 없다.
    private let isPane: Bool
    /// 새 짜임(설정 ▸ 앞으로 만들 기능 ▸ 새 디자인 미리 써 보기). 꺼져 있으면 지금 화면 그대로다.
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false

    init(pattern: BeadPattern, initialStyle: PatternDisplayStyle = .preview, initialZoom: CGFloat = 1,
         justCreated: Bool = false, isPane: Bool = false) {
        self.justCreated = justCreated
        self.isPane = isPane
        _pattern = State(initialValue: pattern)
        _style = State(initialValue: initialStyle)
        _zoom = State(initialValue: initialZoom)
        _baseZoom = State(initialValue: initialZoom)
    }

    /// 인쇄용 PDF 는 Pro, 표시 없는 이미지는 Plus.
    private var canPrint: Bool { subscription.allows(.printablePDF) }
    private var cleanImage: Bool { subscription.allows(.cleanImage) }
    private var isSaved: Bool { store.contains(pattern) }
    /// 무료 한도에 막혀 저장되지 않은 도안을, 가장 오래된 도안 자리에 넣을지 묻는 중인가.
    @State private var confirmsSwap = false
    /// 보관함에서 가장 오래된 도안 (새 도안이 맨 앞에 서므로 맨 뒤).
    private var oldestSaved: BeadPattern? { store.patterns.last }

    /// 화면에서 한 칸의 기본 크기 (pt). `fit` 은 도안 판이 설 자리. 없으면 화면 폭에 맞춘다.
    private func baseCell(fit: CGSize? = nil) -> CGFloat {
        guard let fit else {
            return max(6, min(28, (UIScreen.main.bounds.width - 32) / CGFloat(pattern.width)))
        }
        let cell = min((fit.width - 16) / CGFloat(pattern.width), (fit.height - 16) / CGFloat(pattern.height))
        return max(6, min(28, cell))
    }

    var body: some View {
        // 아이폰 듀오를 펴면 고르는 쪽(가로면 왼쪽, 세로면 아래)에 보기 · 붓 · 색 목록 · 내보내기,
        // 결과 쪽에 도안 판이 선다. 고치기를 켜면 왼쪽에서 붓을 고르고 오른쪽 판을 눌러 칠한다.
        // 접혀 있거나 보통 아이폰이면 지금 화면 그대로다 (LeeoKit Fold).
        FoldSplitView {
            chooseSide
        } result: {
            GeometryReader { proxy in
                chart(fit: CGSize(width: proxy.size.width - 32, height: proxy.size.height - 32))
                    .padding(16)
            }
            .background(Color.hantamBackground.ignoresSafeArea())
        }
        .tint(.hantamAccent)
    }

    private var chooseSide: some View {
        NavigationStack {
            Group {
            if newDesign {
                sheetBody
            } else {
            ZStack {
                Color.hantamBackground.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        if !isSaved {
                            saveLimitBanner
                            swapButton
                        }
                        // 펼친 화면에서는 결과 쪽 판에 크게 서므로 여기서는 그리지 않는다.
                        if !fold.isUnfolded { chart() }
                        stylePicker
                        if isEditing { brushPalette }
                        infoCard
                        if isSaved {
                            MakingRow(pattern: pattern)
                                .padding(14)
                                .background(Color.hantamCard, in: RoundedRectangle(cornerRadius: 16))
                        }
                        // 이미 Pro 인 사람이 도안을 또 하나 만든 순간에만 응원을 부탁한다.
                        // 아직 안 산 사람에게는 페이월이 맞는 길이다.
                        if justCreated, subscription.ownedTier == .pro, let tipJar = subscription.tipJar {
                            LeeoTipAskSlot<HantamSpec>(tipJar: tipJar, reached: HantamTipMoments.reachedNow)
                        }
                        exportCard
                        colorList
                        Spacer(minLength: 30)
                    }
                    .padding(16)
                }
            }
            }
            }
            .navigationTitle(pattern.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isPane {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: {
                            Label("Done", systemImage: "checkmark")
                        }
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if isEditing && !undoStack.isEmpty {
                        Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }
                            .accessibilityLabel(Text("Undo"))
                    }
                    Button {
                        isEditing.toggle()
                        if !isEditing { persist() }
                    } label: {
                        if isEditing {
                            Label("Finish editing", systemImage: "checkmark.circle")
                        } else {
                            Label("Edit", systemImage: "pencil.tip")
                        }
                    }
                    Menu {
                        if newDesign {
                            Button { shareImage() } label: {
                                Label("Share image", systemImage: "square.and.arrow.up")
                            }
                            Button { copyShoppingList() } label: {
                                Label("Copy shopping list", systemImage: "cart")
                            }
                            Divider()
                        }
                        Button { titleDraft = pattern.title; showRename = true } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        if isSaved {
                            Button(role: .destructive) {
                                store.delete(pattern)
                                if !isPane { dismiss() }
                            } label: {
                                Label("Delete pattern", systemImage: "trash")
                            }
                        }
                    } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityLabel(Text("More"))
                }
            }
            .alert("Rename", isPresented: $showRename) {
                TextField("Pattern name", text: $titleDraft)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    let t = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { pattern.title = t; persist() }
                }
            }
            .sheet(item: $replacing) { target in
                ColorReplaceSheet(pattern: pattern, target: target) { newColor in
                    apply(replace: target, with: newColor)
                }
            }
            .sheet(item: $paywallReason) { reason in
                PaywallView(reason: reason)
            }
            .confirmationDialog(Text("Replace “\(oldestSaved?.title ?? "")”?"),
                                isPresented: $confirmsSwap, titleVisibility: .visible) {
                Button("Save and replace", role: .destructive) { swapWithOldest() }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(item: $shareItems) { items in
                ActivityView(items: items.items)
            }
            .onAppear(perform: rerender)
            .onChange(of: style) { _, _ in rerender() }
            .onChange(of: pattern) { _, _ in rerender() }
        }
    }

    // MARK: - 도안 판

    /// 도안 판. `fit` 이 있으면(펼친 화면의 결과 쪽) 그 자리를 다 쓴다.
    private func chart(fit: CGSize? = nil) -> some View {
        let cell = baseCell(fit: fit) * zoom
        let w = CGFloat(pattern.width) * cell
        let h = CGFloat(pattern.height) * cell
        return ScrollView([.horizontal, .vertical], showsIndicators: true) {
            Group {
                if let chartImage {
                    Image(uiImage: chartImage)
                        .resizable()
                        .interpolation(style == .preview ? .high : .none)
                        .frame(width: w, height: h)
                        .onTapGesture(coordinateSpace: .local) { loc in
                            guard isEditing else { return }
                            paint(at: loc, cell: cell)
                        }
                        .transition(.leeoBlur)
                } else {
                    // 그리는 동안은 판 모양의 뼈대, 다 그려지면 흐릿했다가 선명해진다.
                    Rectangle().fill(Color(.systemGray5))
                        .frame(width: w, height: h)
                        .leeoSkeleton(true)
                }
            }
            .animation(.easeOut(duration: 0.35), value: chartImage != nil)
            .padding(8)
        }
        .frame(height: fit == nil ? min(max(h + 16, 220), 460) : nil)
        // 새 짜임에서는 종이 한 장처럼 모서리가 반듯하다.
        .background(Color.white, in: RoundedRectangle(cornerRadius: newDesign ? 0 : 16))
        .overlay(RoundedRectangle(cornerRadius: newDesign ? 0 : 16)
            .stroke(isEditing ? Color.hantamAccent : (newDesign ? Color(.separator) : Color.clear), lineWidth: isEditing ? 2 : 1))
        .gesture(
            MagnificationGesture()
                .onChanged { v in zoom = min(6, max(0.5, baseZoom * v)) }
                .onEnded { _ in baseZoom = zoom }
        )
        // VoiceOver 에는 그림 하나로 보인다 — 크기·색 수를 읽어 주고, 색 바꾸기는 아래 색 목록에서 한다.
        // (칸 하나하나를 손가락 없이 고치는 길은 없다. 두 번 탭이 엉뚱한 칸을 칠하지 않게 자식 동작을 숨긴다.)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Pattern chart"))
        .accessibilityValue(Text(PatternRenderer.infoLines(for: pattern).joined(separator: ", ")))
        .accessibilityAddTraits(.isImage)
        .accessibilityHint(Text("Swap colors from the color list below."))
        // 도안 · 비즈 판은 그림이라 아랍어에서도 뒤집지 않는다. 칸 번호와 누른 자리도 왼쪽에서 셈한다.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var stylePicker: some View {
        Picker("View", selection: $style) {
            Text(pattern.material.kind == .bead ? "Beads" : "Stitches").tag(PatternDisplayStyle.preview)
            Text("Colors").tag(PatternDisplayStyle.color)
            Text("Symbols").tag(PatternDisplayStyle.symbol)
        }
        .pickerStyle(.segmented)
    }

    /// 고치기 붓 — 도안에 쓰인 색 + 빈칸.
    private var brushPalette: some View {
        let symbols = pattern.symbols
        return VStack(alignment: .leading, spacing: 8) {
            if !newDesign {
                Text("Tap a square to change it")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { brush = -1 } label: {
                        ZStack {
                            Circle().stroke(Color.hantamInk.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [3]))
                            Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
                        }
                        .frame(width: 36, height: 36)
                        .overlay(Circle().stroke(Color.hantamAccent, lineWidth: brush == -1 ? 3 : 0).padding(-3))
                    }
                    .accessibilityLabel(Text("Empty"))
                    .accessibilityAddTraits(brush == -1 ? .isSelected : [])
                    ForEach(Array(pattern.colors.enumerated()), id: \.offset) { i, c in
                        Button { brush = i } label: {
                            Circle().fill(c.color)
                                .frame(width: 36, height: 36)
                                .overlay(Circle().stroke(Color.black.opacity(0.1)))
                                // 색만으로 고르지 않게 — 기호 보기·색 목록과 같은 기호를 얹는다.
                                .overlay(Text(symbols[i] ?? "")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(c.isLight ? Color.black : Color.white))
                                .overlay(Circle().stroke(Color.hantamAccent, lineWidth: brush == i ? 3 : 0).padding(-3))
                        }
                        .accessibilityLabel(Text("\(c.code) \(c.name)"))
                        .accessibilityAddTraits(brush == i ? .isSelected : [])
                        .accessibilityInputLabels([Text(c.code), Text(c.name)])
                    }
                }
                .padding(4)
            }
        }
    }

    // MARK: - 정보 · 내보내기

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(PatternRenderer.infoLines(for: pattern), id: \.self) { line in
                Text(line)
                    .font(line == PatternRenderer.infoLines(for: pattern).first ? .headline : .subheadline)
                    .foregroundStyle(Color.hantamInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.hantamCard, in: RoundedRectangle(cornerRadius: 16))
    }

    private var exportCard: some View {
        VStack(spacing: 10) {
            Button { exportPDF() } label: {
                HStack {
                    Image(systemName: "printer.fill").accessibilityHidden(true)
                    Text("Printable pattern (PDF)")
                    Spacer()
                    if !canPrint { proBadge }
                }
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .background(Color.hantamAccentFill, in: RoundedRectangle(cornerRadius: 14))
            }
            HStack(spacing: 10) {
                Button { shareImage() } label: {
                    Label("Share image", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Color.hantamCard, in: RoundedRectangle(cornerRadius: 12))
                }
                Button { copyShoppingList() } label: {
                    Label {
                        Text(copiedList ? LocalizedStringKey("Copied") : LocalizedStringKey("Copy shopping list"))
                    } icon: {
                        LeeoPhaseIcon(copiedList ? .done : .idle, idle: "cart")
                    }
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(Color.hantamCard, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.hantamInk)
            if !cleanImage {
                // 표시 없는 이미지는 Plus — 누르면 그 자리에서 페이월.
                Button { paywallReason = .patternCleanImage } label: {
                    Label("Free images carry a small Hantam mark.", systemImage: "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var proBadge: some View {
        Text("PRO")
            .font(.caption2.weight(.heavy))
            .foregroundStyle(Color.hantamAccentFill)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Color.white, in: Capsule())
    }

    /// 돈을 내지 않고 이 도안을 남기는 길: 가장 오래된 도안과 바꿔 저장한다.
    @ViewBuilder
    private var swapButton: some View {
        if oldestSaved != nil {
            Button { confirmsSwap = true } label: {
                Label("Save this in place of your oldest pattern", systemImage: "arrow.triangle.2.circlepath")
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                    // 아래 '이미지 공유' 단추와 같은 카드 바탕: 글 한 줄이 아니라 누르는 단추로 보이게.
                    .background(Color.hantamCard, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.hantamInk)
        }
    }

    private func swapWithOldest() {
        guard !isSaved, let oldest = oldestSaved else { return }
        store.delete(oldest)
        store.save(pattern)
        HantamEvent.track("pattern_saved_by_swap")
    }

    private var saveLimitBanner: some View {
        Button { paywallReason = .patternSaveLimit } label: {
            HStack(spacing: 10) {
                Image(systemName: "tray.full.fill").accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("This pattern isn’t saved")
                        .font(.body.weight(.semibold))
                    Text("Free keeps \(PatternStore.freeSaveLimit) patterns. Plus keeps them all.")
                        .font(.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.forward").accessibilityHidden(true)
            }
            .foregroundStyle(Color.hantamInk)
            .padding(12)
            .background(Color.hantamMustard.opacity(0.25), in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 색 목록

    private var colorList: some View {
        let symbols = pattern.symbols
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Colors you need")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("Tap to swap")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 8)
            ForEach(pattern.colorUsage, id: \.index) { u in
                colorRow(u, symbol: symbols[u.index])
                Divider()
            }
            Text("Perler, Hama, Artkal and DMC are trademarks of their owners. Colors on screen may differ slightly from the real thing.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.top, 10)
        }
        .padding(14)
        .background(Color.hantamCard, in: RoundedRectangle(cornerRadius: 16))
    }

    /// 색 한 줄 — 기호, 색 번호, 이름, 개수. 누르면 그 색을 통째로 바꾼다.
    private func colorRow(_ u: (index: Int, color: PatternColor, count: Int), symbol: String?) -> some View {
        Button { replacing = ReplaceTarget(index: u.index) } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(u.color.color)
                        .frame(width: 34, height: 34)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.1)))
                    Text(symbol ?? "")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(u.color.isLight ? Color.black : Color.white)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(u.color.code).font(.subheadline.weight(.semibold))
                    Text(u.color.name).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(u.count)")
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .leeoRolling(u.count)
                Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color.hantamInk)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Swap this color for another"))
        .accessibilityInputLabels([Text(u.color.code), Text(u.color.name)])
    }

    // MARK: - 새 짜임 (도안 종이)

    /// 도안 종이 한 장의 순서 그대로 — 위에 모눈 도안, 아래에 색 번호 표.
    /// 내보내기는 아래의 큰 단추(인쇄용 도안)와 더 보기 메뉴(이미지 · 구매 목록)로 갔다.
    private var sheetBody: some View {
        let symbols = pattern.symbols
        return List {
            if !isSaved {
                Button { paywallReason = .patternSaveLimit } label: {
                    Label("This pattern isn’t saved", systemImage: "tray")
                }
                swapButton
            }
            Section {
                // 펼친 화면에서는 결과 쪽 판에 크게 서므로 여기서는 그리지 않는다.
                if !fold.isUnfolded {
                    chart()
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 4, trailing: 16))
                        .listRowSeparator(.hidden)
                }
                stylePicker
                    .listRowSeparator(.hidden)
                if isEditing {
                    brushPalette
                        .listRowSeparator(.hidden)
                }
                Text(PatternRenderer.infoLines(for: pattern).joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if isSaved { MakingRow(pattern: pattern).listRowSeparator(.hidden) }
                if justCreated, subscription.ownedTier == .pro, let tipJar = subscription.tipJar {
                    LeeoTipAskSlot<HantamSpec>(tipJar: tipJar, reached: HantamTipMoments.reachedNow)
                        .listRowSeparator(.hidden)
                }
            }
            Section {
                ForEach(pattern.colorUsage, id: \.index) { u in
                    colorRow(u, symbol: symbols[u.index])
                }
            } header: {
                Text("Colors you need")
            }
        }
        .listStyle(.plain)
        // 가장 큰 일(인쇄용 도안)은 화면 아래에 크게 하나. 나머지 내보내기는 더 보기 메뉴에 있다.
        .safeAreaInset(edge: .bottom) {
            Button { exportPDF() } label: {
                HStack {
                    Image(systemName: "printer.fill").accessibilityHidden(true)
                    Text("Printable pattern (PDF)")
                    Spacer()
                    if !canPrint { proBadge }
                }
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .background(Color.hantamAccentFill, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
        }
    }

    // MARK: - 동작

    private func rerender() {
        let p = pattern, s = style
        let px = max(6, min(28, (2400 / CGFloat(p.longestSide)).rounded()))
        Task.detached(priority: .userInitiated) {
            let img = PatternRenderer.image(for: p, cell: px, style: s, showGrid: s != .preview)
            await MainActor.run { chartImage = img }
        }
    }

    private func paint(at loc: CGPoint, cell: CGFloat) {
        let x = Int(loc.x / cell), y = Int(loc.y / cell)
        guard x >= 0, y >= 0, x < pattern.width, y < pattern.height else { return }
        let i = pattern.index(x: x, y: y)
        guard pattern.cells[i] != brush else { return }
        undoStack.append(pattern.cells)
        if undoStack.count > 50 { undoStack.removeFirst() }
        pattern.cells[i] = brush
        HantamEvent.track("pattern_edited")
    }

    private func undo() {
        guard let last = undoStack.popLast() else { return }
        pattern.cells = last
    }

    private func apply(replace target: ReplaceTarget, with newColor: PatternColor) {
        undoStack.append(pattern.cells)
        if let existing = pattern.colors.firstIndex(of: newColor), existing != target.index {
            // 이미 쓰는 색으로 바꾸면 두 색을 합친다.
            pattern.cells = pattern.cells.map { $0 == target.index ? existing : $0 }
        } else {
            pattern.colors[target.index] = newColor
        }
        persist()
        HantamEvent.track("pattern_color_swapped")
    }

    private func persist() {
        if isSaved { store.save(pattern) }
    }

    private func exportPDF() {
        guard canPrint else { paywallReason = .patternPDF; return }
        let data = PatternRenderer.pdfData(for: pattern)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(safeFileName(pattern.title) + ".pdf")
        do {
            try data.write(to: url, options: .atomic)
            shareItems = ShareItems(items: [url])
            HantamEvent.track("pattern_pdf_exported.\(pattern.material.rawValue)")
        } catch {
            presentAlert(title: NSLocalizedString("Couldn’t make the PDF", comment: "PDF export failed"),
                         message: error.localizedDescription)
        }
    }

    private func shareImage() {
        let style = self.style == .preview ? PatternDisplayStyle.preview : self.style
        let img = PatternRenderer.shareImage(for: pattern, style: style, watermark: !cleanImage)
        shareItems = ShareItems(items: [img])
        HantamEvent.track(cleanImage ? "pattern_image_shared" : "pattern_image_shared.watermarked")
    }

    private func copyShoppingList() {
        UIPasteboard.general.string = PatternRenderer.shoppingList(for: pattern)
        copiedList = true
        HantamEvent.track("pattern_list_copied")
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copiedList = false }
    }

    private func safeFileName(_ s: String) -> String { PatternLibrary.fileName(s) }
}

// MARK: - 색 바꾸기

struct ReplaceTarget: Identifiable {
    let index: Int
    var id: Int { index }
}

struct ColorReplaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let pattern: BeadPattern
    let target: ReplaceTarget
    let onPick: (PatternColor) -> Void
    @State private var query = ""

    private var current: PatternColor { pattern.colors[target.index] }

    /// 지금 색과 가까운 색부터.
    private var candidates: [PatternColor] {
        let base = PatternEngine.Lab(r: current.r, g: current.g, b: current.b)
        let all = pattern.material.palette.sorted {
            PatternEngine.deltaE94(base, .init(r: $0.r, g: $0.g, b: $0.b)) <
            PatternEngine.deltaE94(base, .init(r: $1.r, g: $1.g, b: $1.b))
        }
        guard !query.isEmpty else { return all }
        return all.filter { $0.code.localizedCaseInsensitiveContains(query) || $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List(candidates) { c in
                Button {
                    onPick(c)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 6).fill(c.color)
                            .frame(width: 30, height: 30)
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.black.opacity(0.1)))
                        VStack(alignment: .leading) {
                            Text(c.code).font(.subheadline.weight(.semibold))
                            Text(c.name).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if c == current { Image(systemName: "checkmark").foregroundStyle(Color.hantamAccent).accessibilityHidden(true) }
                    }
                }
                .foregroundStyle(.primary)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(c == current ? .isSelected : [])
                .accessibilityInputLabels([Text(c.code), Text(c.name)])
            }
            .searchable(text: $query, prompt: Text("Color number or name"))
            .navigationTitle(Text("Swap \(current.code)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Label("Cancel", systemImage: "xmark") }
                }
            }
        }
        .tint(.hantamAccent)
    }
}

// MARK: - 공유

struct ShareItems: Identifiable {
    let id = UUID()
    let items: [Any]
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - 응원 부탁 순간

/// 팁을 부탁할 순간 — 저장해 둔 도안 수. 큰 것부터.
@MainActor
enum HantamTipMoments {
    static let patterns = [50, 20, 10]

    static func reached(patterns count: Int) -> [LeeoTipMoment] {
        patterns.filter { count >= $0 }.map {
            LeeoTipMoment(id: "patterns.\($0)",
                          message: String(format: NSLocalizedString("You've made %lld patterns with Hantam",
                                                                    comment: "Tip ask card: how many patterns saved so far"),
                                          count))
        }
    }

    static var reachedNow: [LeeoTipMoment] { reached(patterns: PatternStore.shared.patterns.count) }
}
