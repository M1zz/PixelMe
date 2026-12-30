//
//  PatternMakerView.swift
//  Hantam
//
//  사진 한 장 → 재료·크기·색 수를 고르며 바로 미리 보고 → 도안 만들기.
//

import SwiftUI
import PhotosUI
import LeeoKit

struct PatternMakerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.foldLayout) private var fold
    @ObservedObject private var subscription = SubscriptionManager.shared
    @ObservedObject private var store = PatternStore.shared

    @State private var pickerItem: PhotosPickerItem?
    @State private var original: UIImage?
    @State private var cutout: UIImage?
    @State private var removeBackground = false
    @State private var isRemovingBackground = false
    @State private var settings = PatternSettings()
    @State private var preview: BeadPattern?
    @State private var previewImage: UIImage?
    @State private var isWorking = false
    @State private var renderTask: Task<Void, Never>?
    @State private var paywallReason: PaywallReason?
    @State private var created: BeadPattern?

    /// 사진 고르기를 바로 열지 (홈에서 들어올 때).
    private let startWithPicker: Bool
    private let initialImage: UIImage?
    @State private var showPicker = false
    /// 새 짜임(설정 ▸ 앞으로 만들 기능 ▸ 새 디자인 미리 써 보기). 꺼져 있으면 지금 화면 그대로다.
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false

    init(startWithPicker: Bool = true, initialImage: UIImage? = nil) {
        self.startWithPicker = startWithPicker
        self.initialImage = initialImage
    }

    /// 큰 도안(보드 2장 이상 · 40칸 넘게)은 Plus.
    private var bigAllowed: Bool { subscription.allows(.biggerPatterns) }

    var body: some View {
        // 아이폰 듀오를 펴면 고르는 쪽(가로면 왼쪽, 세로면 아래)에 재료 · 크기 · 색, 결과 쪽에 미리보기가 선다.
        // 접혀 있거나 보통 아이폰이면 지금 화면 그대로다 (LeeoKit Fold).
        FoldSplitView {
            chooseSide
        } result: {
            foldPreviewPane
        }
        .tint(.hantamAccent)
    }

    private var chooseSide: some View {
        NavigationStack {
            ZStack {
                (newDesign ? Color(.systemGroupedBackground) : Color.hantamBackground).ignoresSafeArea()
                if original == nil {
                    emptyState
                } else if newDesign {
                    // 새 짜임: 시스템 양식. 설명 글은 빼고 고를 것만 남긴다.
                    Form {
                        if !fold.isUnfolded {
                            Section { previewCard }
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets())
                        }
                        materialSection
                        sizeSection
                        colorSection
                        if settings.material.kind == .thread { fabricSection }
                        backgroundSection
                    }
                    .safeAreaInset(edge: .bottom) { createButton }
                } else {
                    ScrollView {
                        VStack(spacing: 18) {
                            // 펼친 화면에서는 결과 쪽 판에 크게 서므로 여기서는 그리지 않는다.
                            if !fold.isUnfolded { previewCard }
                            materialSection
                            sizeSection
                            colorSection
                            if settings.material.kind == .thread { fabricSection }
                            backgroundSection
                            Spacer(minLength: 90)
                        }
                        .padding(16)
                    }
                    .safeAreaInset(edge: .bottom) { createButton }
                }
            }
            // 피사계 심도: 요금제 시트가 뜬 동안 만들던 화면이 뒤로 물러난다.
            .leeoDepth(paywallReason != nil)
            .navigationTitle(Text("New pattern"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Label("Cancel", systemImage: "xmark")
                    }
                }
                if original != nil {
                    ToolbarItem(placement: .primaryAction) {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Image(systemName: "photo.on.rectangle")
                        }
                        .accessibilityLabel(Text("Choose another photo"))
                    }
                }
            }
            .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
            .onChange(of: pickerItem) { _, item in loadPhoto(item) }
            .onChange(of: settings) { _, _ in schedulePreview() }
            .onChange(of: removeBackground) { _, on in applyBackgroundChoice(on) }
            .onAppear {
                if let initialImage, original == nil {
                    original = initialImage
                    schedulePreview()
                } else if startWithPicker && original == nil {
                    showPicker = true
                }
            }
            .sheet(item: $paywallReason) { reason in
                PaywallView(reason: reason)
            }
            .fullScreenCover(item: $created, onDismiss: { dismiss() }) { pattern in
                PatternDetailView(pattern: pattern, justCreated: true)
            }
        }
    }

    /// 펼친 화면의 결과 쪽 판. 사진을 고르기 전에는 세 걸음 안내, 고른 뒤에는 판을 가득 채운 미리보기.
    private var foldPreviewPane: some View {
        ZStack {
            Color.hantamBackground.ignoresSafeArea()
            if original == nil {
                PatternStepsRow().padding(24)
            } else {
                VStack(spacing: 12) {
                    previewImageBox
                    previewInfo
                }
                .padding(16)
            }
        }
    }

    // MARK: - 사진 없음

    private var emptyState: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.badge.plus")
                .font(.system(size: 54))
                .foregroundStyle(Color.hantamAccent)
                .accessibilityHidden(true)
            Text("Pick a photo to turn into a pattern")
                .font(.headline)
                .foregroundStyle(Color.hantamInk)
                .multilineTextAlignment(.center)
            Text("Pets, faces, logos and characters all work. Photos with a clear subject turn out best.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Text("Choose a photo")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: 260, minHeight: 50)
                    .background(Color.hantamAccentFill, in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(32)
    }

    // MARK: - 미리보기

    private var previewCard: some View {
        VStack(spacing: 10) {
            previewImageBox
                .frame(height: 300)
            previewInfo
        }
    }

    private var previewImageBox: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(newDesign ? Color.clear : Color.hantamCard)
            if let previewImage {
                Image(uiImage: previewImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .padding(12)
                    .accessibilityLabel(Text("Pattern preview"))
                    // 배경을 지우는 동안은 흐릿하게, 끝나면 선명하게.
                    .leeoBlurIn(!isRemovingBackground)
                    .transition(.leeoBlur)
            }
            if isWorking || isRemovingBackground {
                ProgressView().controlSize(.large)
            }
        }
        .animation(.easeOut(duration: 0.35), value: previewImage != nil)
    }

    @ViewBuilder
    private var previewInfo: some View {
        if let preview {
            Text(PatternRenderer.infoLines(for: preview).dropFirst().joined(separator: " · "))
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .leeoRolling(PatternRenderer.infoLines(for: preview))
        }
    }

    // MARK: - 재료

    private var materialSection: some View {
        section(title: "Material") {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Material", selection: $settings.material) {
                    ForEach(PatternMaterial.allCases) { m in
                        Text(m.brandName).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: settings.material) { _, m in
                    settings.longestSide = min(max(settings.longestSide, m.minSide), bigAllowed ? m.proMaxSide : m.freeMaxSide)
                    if !m.sizePresets.contains(settings.longestSide) { settings.longestSide = m.defaultSide }
                    settings.maxColors = m.defaultMaxColors
                    HantamEvent.track("pattern_material.\(m.rawValue)")
                }
                if !newDesign {
                    Text(settings.material.kindName)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - 크기

    private var sizeSection: some View {
        let m = settings.material
        return section(title: "Size", showsTitle: !newDesign) {
            if newDesign {
                // 빠른 선택지는 시스템 메뉴 한 줄로. 잠긴 크기를 고르면 그 자리에서 요금제를 연다.
                Picker(selection: Binding(
                    get: { settings.longestSide },
                    set: { side in
                        if !bigAllowed && side > m.freeMaxSide { paywallReason = .patternSize } else { settings.longestSide = side }
                    }
                )) {
                    ForEach(Array(Set(m.sizePresets + [settings.longestSide])).sorted(), id: \.self) { side in
                        if !bigAllowed && side > m.freeMaxSide {
                            Label { sizeName(side) } icon: { Image(systemName: "lock") }.tag(side)
                        } else {
                            sizeName(side).tag(side)
                        }
                    }
                } label: {
                    Text("Size")
                }
                Stepper(value: $settings.longestSide, in: m.minSide...(bigAllowed ? m.proMaxSide : m.freeMaxSide)) {
                    Text("Longest side: \(settings.longestSide)")
                        .leeoRolling(settings.longestSide)
                }
            } else {
            VStack(alignment: .leading, spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(m.sizePresets, id: \.self) { side in
                            let locked = !bigAllowed && side > m.freeMaxSide
                            Button {
                                if locked {
                                    paywallReason = .patternSize
                                } else {
                                    settings.longestSide = side
                                }
                            } label: {
                                sizeChip(side: side, locked: locked, selected: settings.longestSide == side)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(settings.longestSide == side ? .isSelected : [])
                            .accessibilityValue(locked ? Text("Plus") : Text(verbatim: ""))
                            .accessibilityInputLabels([Text("\(side)")])
                        }
                    }
                }
                Stepper(value: $settings.longestSide, in: m.minSide...(bigAllowed ? m.proMaxSide : m.freeMaxSide)) {
                    Text("Longest side: \(settings.longestSide)")
                        .font(.body)
                        .leeoRolling(settings.longestSide)
                }
                if !bigAllowed {
                    Button {
                        paywallReason = .patternSize
                    } label: {
                        Label(m.kind == .bead
                              ? LocalizedStringKey("Free patterns fit one pegboard. Plus goes up to 4 × 4 boards.")
                              : LocalizedStringKey("Free patterns go up to 40 stitches. Plus goes up to 200."),
                              systemImage: "lock.fill")
                            .font(.body)
                            .foregroundStyle(Color.hantamAccent)
                            .multilineTextAlignment(.leading)
                    }
                }
            }
            }
        }
    }

    /// 크기 한 줄의 이름 — 칸 수와 보드 장수(비즈) 또는 완성 길이(십자수).
    private func sizeName(_ side: Int) -> Text {
        if let b = settings.material.boardSize {
            let n = (side + b - 1) / b
            return Text(verbatim: "\(side) · ") + Text("\(n * n) boards")
        }
        let cm = Double(side) / (Double(settings.fabricCount) / 2.54)
        return Text(verbatim: "\(side) · " + String(format: "%.0f cm", cm))
    }

    private func sizeChip(side: Int, locked: Bool, selected: Bool) -> some View {
        let m = settings.material
        return VStack(spacing: 2) {
            HStack(spacing: 3) {
                Text("\(side)")
                    .font(.body.bold())
                if locked { Image(systemName: "lock.fill").font(.caption2).accessibilityHidden(true) }
            }
            if let b = m.boardSize {
                let n = (side + b - 1) / b
                Text("\(n * n) boards")
                    .font(.body)
            } else {
                let cm = Double(side) / (Double(settings.fabricCount) / 2.54)
                Text(String(format: "%.0f cm", cm))
                    .font(.body)
            }
        }
        .foregroundStyle(selected ? Color.white : Color.hantamInk)
        .frame(minWidth: 64, minHeight: 50)
        .padding(.horizontal, 6)
        .background(selected ? Color.hantamAccentFill : Color.hantamCard, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.hantamInk.opacity(0.1)))
        .accessibilityElement(children: .combine)
    }

    // MARK: - 색 수

    private var colorSection: some View {
        section(title: "Colors") {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Up to \(settings.maxColors) colors")
                        .font(.body)
                        .leeoRolling(settings.maxColors)
                    Spacer()
                }
                Slider(value: Binding(
                    get: { Double(settings.maxColors) },
                    set: { settings.maxColors = Int($0.rounded()) }
                ), in: 2...50, step: 1) {
                    Text("Colors")
                }
                .accessibilityValue(Text("Up to \(settings.maxColors) colors"))
                if !newDesign {
                    Text("Fewer colors means fewer bags of beads to buy.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var fabricSection: some View {
        section(title: "Fabric") {
            Picker("Fabric", selection: $settings.fabricCount) {
                ForEach([11, 14, 16, 18], id: \.self) { ct in
                    Text("\(ct)-count").tag(ct)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var backgroundSection: some View {
        section(title: "Background") {
            Toggle("Remove background", isOn: $removeBackground)
                .disabled(isRemovingBackground)
        }
    }

    // MARK: - 만들기

    private var createButton: some View {
        Button {
            createPattern()
        } label: {
            Text("Make pattern")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Color.hantamAccentFill, in: RoundedRectangle(cornerRadius: 16))
        }
        .disabled(preview == nil || isWorking)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .background((newDesign ? Color(.systemGroupedBackground) : Color.hantamBackground).opacity(0.95))
    }

    @ViewBuilder
    private func section<Content: View>(title: LocalizedStringKey, showsTitle: Bool = true,
                                        @ViewBuilder content: () -> Content) -> some View {
        if newDesign {
            // 줄 이름이 곧 제목인 묶음(크기)은 제목을 한 번만 쓴다.
            Section { content() } header: { if showsTitle { Text(title) } }
        } else {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.hantamCard, in: RoundedRectangle(cornerRadius: 16))
        }
    }

    // MARK: - 동작

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else { return }
            original = image
            cutout = nil
            removeBackground = false
            HantamEvent.track("pattern_photo_picked")
            schedulePreview()
        }
    }

    private func applyBackgroundChoice(_ on: Bool) {
        guard on, cutout == nil, let original else { schedulePreview(); return }
        isRemovingBackground = true
        BackgroundRemovalManager.removeBackgroundSmart(from: original) { result in
            DispatchQueue.main.async {
                isRemovingBackground = false
                if let result {
                    cutout = result
                } else {
                    removeBackground = false
                    presentAlert(title: NSLocalizedString("Couldn’t find a subject", comment: "Background removal failed title"),
                                 message: NSLocalizedString("Try a photo where the subject stands out from the background.", comment: "Background removal failed message"))
                }
                schedulePreview()
            }
        }
    }

    private var sourceImage: UIImage? {
        removeBackground ? (cutout ?? original) : original
    }

    private func schedulePreview() {
        guard let source = sourceImage else { return }
        renderTask?.cancel()
        isWorking = true
        let s = settings
        renderTask = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if Task.isCancelled { return }
            let result = await Task.detached(priority: .userInitiated) { () -> (BeadPattern, UIImage)? in
                guard let p = PatternEngine.makePattern(from: source, settings: s, title: "") else { return nil }
                let cell = max(4, min(24, (900 / CGFloat(p.longestSide)).rounded()))
                return (p, PatternRenderer.image(for: p, cell: cell, style: .preview, showGrid: false))
            }.value
            if Task.isCancelled { return }
            preview = result?.0
            previewImage = result?.1
            isWorking = false
        }
    }

    private func createPattern() {
        guard var p = preview else { return }
        let n = store.patterns.count + 1
        p.title = String(format: NSLocalizedString("My pattern %lld", comment: "Default pattern title"), n)
        p.id = UUID()
        p.createdAt = Date()
        if store.canSaveMore { store.save(p) }
        HantamEvent.track("pattern_created.\(p.material.rawValue)")
        created = p
    }
}

extension PaywallReason: Identifiable {
    var id: String { rawValue }
}
