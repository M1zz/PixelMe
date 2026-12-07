//
//  HantamTheme.swift
//  Hantam
//
//  한땀 브랜드 색 — 따뜻한 면천 바탕에 빨간 실. 밝은·어두운 화면 모두.
//

import SwiftUI
import UIKit

extension Color {
    // 실 색 — Assets.xcassets 의 colorset(기본 · 고대비 · 어두운 화면 · 둘 다).
    // 글자 색은 바탕 대비 4.5:1, 고대비에서는 7:1 이상.

    /// 홍실 — 주 강조 글자 · 아이콘.
    static let hantamAccent = Color("ThreadRed")

    /// 홍실 천 — 흰 글자를 얹는 빨간 바탕(주 버튼 · 큰 카드).
    static let hantamAccentFill = Color("ThreadRedFill")

    /// 겨자실 — 뱃지 바탕(검은 글자) · 보조 강조.
    static let hantamMustard = Color("ThreadMustard")

    /// 청록실 — 단계 번호 · '사용 중' 표시.
    static let hantamTeal = Color("ThreadTeal")

    /// 면천 바탕.
    static let hantamBackground = Color("Linen")

    /// 카드.
    static let hantamCard = Color("LinenCard")

    /// 먹실 — 본문 글자.
    static let hantamInk = Color("InkThread")
}

/// 앱 고유 이벤트 이름. 허브는 이름만 받으므로 갈래는 이름 안에 `.` 으로 붙인다.
enum HantamEvent {
    static func paywallShown(_ reason: PaywallReason) {
        LeeoAnalyticsBridge.track("paywall_shown.\(reason.rawValue)")
    }
    static func track(_ name: String) {
        LeeoAnalyticsBridge.track(name)
    }
}

/// 결제 화면을 띄운 계기 — 허브에서 "어디서 사려고 했나" 를 본다.
enum PaywallReason: String {
    case homeBanner = "home_banner"
    case onboarding
    case settings
    case patternSize = "pattern_size"
    case patternPDF = "pattern_pdf"
    case patternCleanImage = "pattern_clean_image"
    case patternSaveLimit = "pattern_save_limit"
    case pixelSize = "pixel_size"
    case palette
    case dithering
    case boardSize = "board_size"
    case filterPack = "filter_pack"
    case advanced
}
