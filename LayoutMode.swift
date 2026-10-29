// LayoutMode.swift V1
// 1. 新規追加
// 2. 目的: iPhone Duo（折りたたみ端末）への対応
//    - 従来の UIDevice.current.userInterfaceIdiom による iPad/iPhone 分岐では、
//      idiom が .phone のまま内側画面が 669x951pt になる iPhone Duo を拾えない。
//    - 実際のウィンドウサイズからレイアウトを決め、折りたたみ/展開に追従させる。
// 3. 全文差し替えルール適用

import SwiftUI

// MARK: - Layout Mode

/// ウィンドウの実サイズから決めるレイアウト種別。
///
/// 判定の参考値（pt）:
/// - iPhone 17 Pro Max:      440 x 956  → 短辺 440 → .compact
/// - iPhone Duo カバー画面:   466 x 678  → 短辺 466 → .compact
/// - iPhone Duo 内側画面:     669 x 951  → 短辺 669 → .wide
/// - iPad mini:              744 x 1133 → 短辺 744 → .wide
enum PlalogLayoutMode {
    /// 通常の iPhone、および iPhone Duo を折りたたんだ状態
    case compact
    /// iPad、および iPhone Duo を展開した状態
    case wide

    /// .wide と判定する短辺のしきい値。
    /// iPhone Duo のカバー画面(466)と内側画面(669)の間に取る。
    /// 横向きの iPhone を誤って .wide にしないよう、長辺ではなく短辺で比較する。
    static let wideThreshold: CGFloat = 600

    static func mode(for size: CGSize) -> PlalogLayoutMode {
        // iPad は従来どおり常に .wide（Stage Manager で小さくしても iPad UI を保つ）
        if UIDevice.current.userInterfaceIdiom == .pad { return .wide }
        guard size.width > 0, size.height > 0 else { return .compact }
        return min(size.width, size.height) >= wideThreshold ? .wide : .compact
    }
}

// MARK: - Environment

private struct PlalogLayoutModeKey: EnvironmentKey {
    static let defaultValue: PlalogLayoutMode = .compact
}

extension EnvironmentValues {
    /// 現在のウィンドウサイズから決まるレイアウト種別。
    /// ルート（PlalogApp）が `.plalogLayoutModeReader()` で注入する。
    var plalogLayoutMode: PlalogLayoutMode {
        get { self[PlalogLayoutModeKey.self] }
        set { self[PlalogLayoutModeKey.self] = newValue }
    }
}

// MARK: - Reader

private struct PlalogLayoutModeReader: ViewModifier {
    // 初期値は従来の idiom 判定と同じ（iPad なら .wide）。
    // 実サイズが確定した時点で onGeometryChange が上書きする。
    @State private var mode: PlalogLayoutMode = PlalogLayoutMode.mode(for: .zero)

    func body(content: Content) -> some View {
        content
            .environment(\.plalogLayoutMode, mode)
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { newSize in
                let newMode = PlalogLayoutMode.mode(for: newSize)
                if newMode != mode { mode = newMode }
            }
    }
}

extension View {
    /// ルートビューに付けて、配下に `\.plalogLayoutMode` を供給する。
    func plalogLayoutModeReader() -> some View {
        modifier(PlalogLayoutModeReader())
    }
}
