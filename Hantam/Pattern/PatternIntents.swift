//
//  PatternIntents.swift
//  Hantam
//
//  "한땀으로 도안 만들어줘" — 도안 만들기를 바로 연다.
//  단축어에서 사진을 넘기면(사진 공유 → 단축어) 그 사진으로 바로 도안을 만든다.
//  저장한 내 도안은 Spotlight · Siri 가 이름으로 찾는다. 누르면 그 도안이 열린다.
//  색인(IndexedEntity)은 iOS 18 부터라 그 부분만 나눠 둔다.
//
//  "한땀에서 버섯 재료 목록" — 앱을 열지 않고 구매 목록(여유분 포함)을 글로 돌려준다. 메모 · 미리 알림으로 이어진다.
//  "한땀에서 버섯 PDF로" — 인쇄용 도안 PDF 파일을 돌려준다(Pro · 화면의 인쇄용 도안과 같은 규칙).
//  내 도안은 손으로 만든 사진 도안이다 — 잠긴 화면에서는 꺼내지 않는다.
//

import AppIntents
import CoreSpotlight
import CoreTransferable
import UIKit
import UniformTypeIdentifiers

@MainActor @Observable
final class PatternRouter {
    struct Photo: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    static let shared = PatternRouter()
    /// 늘어날 때마다 도안 만들기를 연다(사진은 그 안에서 고른다).
    var makerRequest = 0
    /// 단축어가 넘긴 사진. 그 사진으로 도안 만들기를 연다.
    var photo: Photo?
    /// 열어 달라는 내 도안. 첫 화면이 그 도안을 열고 비운다.
    var patternID: UUID?
}

struct MakePatternIntent: AppIntent {
    static let title = LocalizedStringResource("Make a Pattern", comment: "Siri: turn a photo into a bead or cross-stitch pattern")
    static let description = IntentDescription(
        LocalizedStringResource("Turns a photo into a bead or cross-stitch pattern. Opens the photo picker if no photo is given.", comment: "Siri: make pattern description")
    )
    static let openAppWhenRun = true

    /// 그림이 아닌 파일은 읽지 못해 걸러진다.
    @Parameter(title: LocalizedStringResource("Photo", comment: "Siri: photo parameter"),
               description: LocalizedStringResource("The photo to turn into a pattern", comment: "Siri: photo parameter description"))
    var photo: IntentFile?

    @MainActor
    func perform() async throws -> some IntentResult {
        if let data = photo?.data, let image = UIImage(data: data) {
            PatternRouter.shared.photo = .init(image: image)
        } else {
            PatternRouter.shared.makerRequest &+= 1
        }
        return .result()
    }
}

// MARK: - 구매 목록 · 인쇄용 PDF (앱을 열지 않는다)

struct PatternShoppingListIntent: AppIntent {
    static let title = LocalizedStringResource("Get Shopping List", comment: "Siri: get the bead/thread shopping list of a saved pattern")
    static let description = IntentDescription(
        LocalizedStringResource("Returns the colors and counts a saved pattern needs, with spares for beads, as text.", comment: "Siri: shopping list description")
    )
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: LocalizedStringResource("Pattern", comment: "Siri/Spotlight: one saved bead or cross-stitch pattern"),
               requestValueDialog: IntentDialog(LocalizedStringResource("Which pattern?", comment: "Siri: asks which saved pattern")))
    var target: PatternEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Shopping list for \(\.$target)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let pattern = try PatternLibrary.pattern(target.id)
        let usage = pattern.colorUsage
        return .result(
            value: PatternRenderer.shoppingList(for: pattern),
            dialog: IntentDialog(LocalizedStringResource("\(pattern.title) needs \(usage.count) colors, \(pattern.filledCount) in all.",
                                                         comment: "Siri: shopping list summary. Arguments: pattern name, number of colors, total beads or stitches"))
        )
    }
}

struct ExportPatternPDFIntent: AppIntent {
    static let title = LocalizedStringResource("Make Printable PDF", comment: "Siri: export a saved pattern as a printable PDF")
    static let description = IntentDescription(
        LocalizedStringResource("Returns a saved pattern as a printable PDF with the color list and symbol chart.", comment: "Siri: printable PDF description")
    )
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @Parameter(title: LocalizedStringResource("Pattern", comment: "Siri/Spotlight: one saved bead or cross-stitch pattern"),
               requestValueDialog: IntentDialog(LocalizedStringResource("Which pattern?", comment: "Siri: asks which saved pattern")))
    var target: PatternEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Printable PDF of \(\.$target)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> & ProvidesDialog {
        // 화면의 인쇄용 도안과 같은 Pro 규칙
        guard SubscriptionManager.shared.allows(.printablePDF) else { throw PatternIntentError.needsPro }
        let pattern = try PatternLibrary.pattern(target.id)
        let file = IntentFile(data: PatternRenderer.pdfData(for: pattern),
                              filename: PatternLibrary.fileName(pattern.title) + ".pdf", type: .pdf)
        return .result(
            value: file,
            dialog: IntentDialog(LocalizedStringResource("Here’s the printable PDF of \(pattern.title).", comment: "Siri: PDF ready. Argument is the pattern name"))
        )
    }
}

enum PatternIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notFound
    case needsPro

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notFound:
            LocalizedStringResource("That pattern isn’t saved anymore.", comment: "Siri: the saved pattern was not found")
        case .needsPro:
            LocalizedStringResource("Printable PDF patterns are part of Pro. Open Hantam to see the plans.", comment: "Siri: printable PDF needs Pro")
        }
    }
}

// MARK: - 내 도안

struct PatternEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Pattern", comment: "Siri/Spotlight: one saved bead or cross-stitch pattern")
    )
    static let defaultQuery = PatternQuery()

    let id: UUID
    let title: String
    /// "Perler · 29×29" 처럼 재료와 크기.
    let summary: String
    let createdAt: Date

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(summary)")
    }

    init(_ pattern: BeadPattern) {
        id = pattern.id
        title = pattern.title
        summary = "\(pattern.material.brandName) · \(pattern.width)×\(pattern.height)"
        createdAt = pattern.createdAt
    }
}

/// 단축어에서 글을 받는 동작으로 넘기면 "버섯 · Perler · 29×29" 가 간다.
extension PatternEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { "\($0.title) · \($0.summary)" }
    }
}

@available(iOS 18.0, *)
extension PatternEntity: IndexedEntity {
    var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet
        set.contentDescription = summary
        set.contentCreationDate = createdAt
        return set
    }
}

struct PatternQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [PatternEntity] {
        let wanted = Set(identifiers)
        return await PatternLibrary.read().filter { wanted.contains($0.id) }.map(PatternEntity.init)
    }

    /// 도안 이름에서 찾는다(대소문자 · 악센트 무시).
    func entities(matching string: String) async throws -> [PatternEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return await PatternLibrary.read()
            .filter { $0.title.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            .map(PatternEntity.init)
    }

    /// 최근에 만든 도안부터 (저장 순서가 곧 최신순이다).
    func suggestedEntities() async throws -> [PatternEntity] {
        await PatternLibrary.read().prefix(20).map(PatternEntity.init)
    }
}

/// 내 도안을 연다. Spotlight · Siri 결과를 누르면 여기로 온다.
struct OpenPatternIntent: OpenIntent {
    static let title = LocalizedStringResource("Open Pattern", comment: "Siri/Spotlight: open a saved pattern")
    static let description = IntentDescription(
        LocalizedStringResource("Opens one of your saved patterns.", comment: "Siri: open pattern description")
    )

    @Parameter(title: LocalizedStringResource("Pattern", comment: "Siri/Spotlight: one saved bead or cross-stitch pattern"),
               description: LocalizedStringResource("The saved pattern to open", comment: "Siri: pattern parameter description"))
    var target: PatternEntity

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        PatternRouter.shared.patternID = target.id
        return .result()
    }
}

@MainActor
enum PatternLibrary {
    /// 앱과 같은 도안 목록(PatternStore.shared). 화면 없이 돌 때도 같은 것을 읽는다.
    static func read() -> [BeadPattern] { PatternStore.shared.patterns }

    static func pattern(_ id: UUID) throws -> BeadPattern {
        guard let p = read().first(where: { $0.id == id }) else { throw PatternIntentError.notFound }
        return p
    }

    /// 파일 이름에 못 쓰는 글자를 '-' 로. 이름이 비면 "Hantam".
    nonisolated static func fileName(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let cleaned = s.components(separatedBy: bad).joined(separator: "-")
        return cleaned.isEmpty ? "Hantam" : cleaned
    }

    /// Spotlight 에 싣는 도안을 지금 것에 맞춘다. 앱을 열 때와 뒤로 보낼 때 부른다.
    static func reindex() async {
        guard #available(iOS 18.0, *) else { return }
        let index = CSSearchableIndex.default()
        try? await index.deleteAppEntities(ofType: PatternEntity.self)
        try? await index.indexAppEntities(read().map(PatternEntity.init))
        // "한땀에서 버섯 재료 목록" — Siri 가 도안 이름을 알아듣게
        HantamShortcuts.updateAppShortcutParameters()
    }
}

// MARK: - Siri 문구

struct HantamShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: MakePatternIntent(),
            phrases: ["Create a new pattern in \(.applicationName)", "Make a pattern with \(.applicationName)", "Turn a photo into a pattern with \(.applicationName)"],
            shortTitle: "Make a Pattern",
            systemImageName: "square.grid.3x3"
        )
        AppShortcut(
            intent: PatternShoppingListIntent(),
            phrases: [
                "Show me my shopping list in \(.applicationName)",
                "Shopping list for \(\.$target) in \(.applicationName)",
                "What do I need for \(\.$target) in \(.applicationName)",
                "Get a shopping list from \(.applicationName)"
            ],
            shortTitle: "Shopping List",
            systemImageName: "cart"
        )
        AppShortcut(
            intent: ExportPatternPDFIntent(),
            phrases: [
                "Make a printable PDF of my pattern in \(.applicationName)",
                "Make a PDF of \(\.$target) in \(.applicationName)",
                "Print a pattern from \(.applicationName)"
            ],
            shortTitle: "Printable PDF",
            systemImageName: "printer"
        )
    }
}
