//
//  Making.swift
//  Hantam · RowWidget
//
//  지금 만들고 있는 도안과, 몇 줄까지 놓았는지. 앱이 적고 위젯이 읽는다. 위젯의 단추로도 한 줄을 더한다.
//

import AppIntents
import Foundation
import WidgetKit

struct Making: Codable, Equatable {
    let id: UUID
    var title: String
    var rows: Int
    var done: Int

    var fraction: Double { rows > 0 ? Double(done) / Double(rows) : 0 }
    var isFinished: Bool { done >= rows }
}

struct MakingStore {
    static let groupID = "group.com.leeo.PixelMe"
    static let shared = MakingStore(defaults: UserDefaults(suiteName: groupID) ?? .standard)
    private static let currentKey = "making.current"
    private static let doneKey = "making.done"
    let defaults: UserDefaults

    /// 마지막으로 줄을 센 도안.
    var current: Making? {
        defaults.data(forKey: Self.currentKey).flatMap { try? JSONDecoder().decode(Making.self, from: $0) }
    }

    /// 도안마다 센 줄은 따로 남는다.
    func done(_ id: UUID) -> Int { (defaults.dictionary(forKey: Self.doneKey) as? [String: Int])?[id.uuidString] ?? 0 }

    func set(_ making: Making) {
        var making = making
        making.done = min(max(0, making.done), making.rows)
        var all = defaults.dictionary(forKey: Self.doneKey) as? [String: Int] ?? [:]
        all[making.id.uuidString] = making.done
        defaults.set(all, forKey: Self.doneKey)
        defaults.set(try? JSONEncoder().encode(making), forKey: Self.currentKey)
    }

    /// 지운 도안은 위젯에서도 내린다.
    func forget(_ id: UUID) {
        var all = defaults.dictionary(forKey: Self.doneKey) as? [String: Int] ?? [:]
        all[id.uuidString] = nil
        defaults.set(all, forKey: Self.doneKey)
        if current?.id == id { defaults.removeObject(forKey: Self.currentKey) }
    }

    static var pictureURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)?.appendingPathComponent("making.png")
    }
}

/// 위젯의 "한 줄 끝" 단추.
struct FinishRowIntent: AppIntent {
    static let title = LocalizedStringResource("Finish a Row", comment: "Widget button: mark one more row of the pattern as done")
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        if var making = MakingStore.shared.current {
            making.done += 1
            MakingStore.shared.set(making)
        }
        return .result()
    }
}
