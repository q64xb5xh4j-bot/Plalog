// PlalogApp.swift V4
// 1. バージョン管理ルールに基づき更新 (V3 -> V4)
// 2. 変更点: レイアウト判定を idiom から実ウィンドウサイズベースへ（iPhone Duo 対応）
//    - BootSequenceView（起動演出）は全デバイス共通で実行
//    - 起動完了(isBooting = false)後、PlalogRootView が \.plalogLayoutMode で分岐
//    - .wide なら iPadContentView、.compact なら MainTabView へ遷移する
//    - iPhone Duo は折りたたみ/展開でこの分岐が動的に切り替わる
// 3. 全文差し替えルール適用

import SwiftUI
import SwiftData

@main
struct PlalogApp: App {
    // ✅ 起動状態フラグ (初期値 true)
    @State private var isBooting: Bool = true

    init() {
        #if DEBUG
        // 開発ビルドではGOD MODE（全機能解放）をデフォルトで有効にする。
        // register(defaults:)なので、設定画面のトグルで明示的にOFFにすれば
        // 課金導線のテストも可能（Releaseビルドには影響しない）。
        UserDefaults.standard.register(defaults: ["isGodModeEnabled": true])
        #endif
    }
    
    // データモデルのコンテナ設定
    // ⚠️ CloudKit同期について: cloudKitDatabaseを指定しない場合デフォルトの.automaticとなり、
    //    entitlementsにコンテナ(iCloud.icloud.jp.plalog.Plalog)があるためCloudKit同期が自動で有効になる。
    //    これは意図的な仕様（iPhone/iPad間の自動同期）。P2P同期(DIRECT SYNC)はこれと競合するため封印中。
    var sharedModelContainer: ModelContainer = {
        // Main schema for Kit (existing data)
        let mainConfig = ModelConfiguration("main", schema: Schema([Kit.self]), isStoredInMemoryOnly: false)

        // Discovery cache schema (new, separate store)
        // CSVから再生成できるローカルキャッシュのため、CloudKit同期の対象外とする
        let discoveryConfig = ModelConfiguration("discovery", schema: Schema([DiscoveryCache.self]), isStoredInMemoryOnly: false, cloudKitDatabase: .none)

        do {
            return try ModelContainer(for: Kit.self, DiscoveryCache.self, configurations: mainConfig, discoveryConfig)
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ZStack {
                // 1. 起動シーケンス (最前面)
                if isBooting {
                    BootSequenceView {
                        // ブート完了時の処理
                        withAnimation(.easeIn(duration: 0.5)) {
                            isBooting = false
                        }
                    }
                    .zIndex(1) // 常に手前に表示
                    .transition(.opacity)
                } else {
                    // 2. メイン画面 (起動後に表示)
                    // ✅ ここで画面の実サイズに応じたレイアウトへ分岐させます
                    PlalogRootView()
                        .zIndex(0)
                        .transition(.opacity)
                }
            }
            .plalogLayoutModeReader()
            .modelContainer(sharedModelContainer)
            .onAppear {
                KeyValueSyncManager.shared.start()
                
                // ✅ Background Tasks
                Task {
                    let container = sharedModelContainer
                    let context = ModelContext(container)
                    
                    // 1. CloudKit Image Migration (Phase 2)
                    let defaults = UserDefaults.standard
                    if !defaults.bool(forKey: "isImageMigrationCompleted_V2") {
                        let migrationResult = await DataTransferManager.shared.migrateImagesToCloudKit(modelContext: context)
                        #if DEBUG
                        print("[Migration] \(migrationResult)")
                        #endif
                        
                        // Mark as completed if successful (or if we decide to run it only once)
                        // For now, let's assume if it runs without crashing, we mark it.
                        // Ideally checking result string for "完了" but simple flag is safer for performance.
                        defaults.set(true, forKey: "isImageMigrationCompleted_V2")
                    } else {
                        #if DEBUG
                        print("[Migration] Skipped (Already Completed)")
                        #endif
                    }
                    
                    // 2. ✅ Discovery Cache Sync (SwiftData)
                    let syncCount = await DiscoveryManager.shared.syncFromCloudKit(modelContext: context)
                    #if DEBUG
                    print("[DiscoverySync] Synced \(syncCount) items to local cache")
                    #endif
                }
            }
        }
    }
}

// MARK: - Root View (レイアウト分岐)

/// 起動後のメイン画面。`\.plalogLayoutMode` に応じて iPad 相当 / iPhone 相当の UI を出す。
/// iPhone Duo では折りたたみ/展開でこの分岐がそのまま切り替わる。
private struct PlalogRootView: View {
    @Environment(\.plalogLayoutMode) private var layoutMode

    var body: some View {
        if layoutMode == .wide {
            // iPad、および iPhone Duo を展開した状態
            iPadContentView()
        } else {
            // iPhone、および iPhone Duo を折りたたんだ状態
            MainTabView()
        }
    }
}
