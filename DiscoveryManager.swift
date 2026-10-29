//
//  DiscoveryManager.swift
//  Plalog
//
//  Created for API-Free Architecture V1.
//

import Foundation
import CloudKit
import SwiftUI
import SwiftData
import Combine

struct DiscoveryRecord: Identifiable {
    let id: String // JAN Code
    let title: String
    let maker: String
    let scale: String
    let series: String
    let grade: String
    let discovererName: String
    let discoveredDate: Date
    let imageAsset: CKAsset?
    let isLocked: Bool
    let voteCount: Int
}

@MainActor
class DiscoveryManager: ObservableObject {
    static let shared = DiscoveryManager()
    
    // Explicitly use the container ID from entitlements to avoid mismatch
    private let container = CKContainer(identifier: "iCloud.icloud.jp.plalog.Plalog")
    private lazy var publicDB = container.publicCloudDatabase
    
    @Published var topDiscoverers: [(name: String, count: Int)] = []
    
    // MARK: - Check Discovery Status
    func checkDiscovery(jan: String) async -> DiscoveryRecord? {
        // Debug: Check Account Status
        if let status = try? await container.accountStatus() {
            #if DEBUG
            print("🕵️ [DiscoveryManager] iCloud Account Status: \(status.rawValue)")
            #endif
        }

        let recordID = CKRecord.ID(recordName: jan)
        #if DEBUG
        print("🕵️ [DiscoveryManager] Checking existence for JAN: \(jan)")
        #endif
        
        do {
            let record = try await publicDB.record(for: recordID)
            #if DEBUG
            print("✅ [DiscoveryManager] Found existing record: \(record.recordID.recordName)")
            #endif
            return DiscoveryRecord(
                id: jan,
                title: (record["title"] as? String) ?? "Unknown",
                maker: (record["maker"] as? String) ?? "Unknown",
                scale: (record["scale"] as? String) ?? "",
                series: (record["series"] as? String) ?? "",
                grade: (record["grade"] as? String) ?? "",
                discovererName: (record["discovererName"] as? String) ?? "Anonymous",
                discoveredDate: (record["discoveredDate"] as? Date) ?? Date(),
                imageAsset: record["imageAsset"] as? CKAsset,
                isLocked: (record["isLocked"] as? Int) == 1,
                voteCount: (record["voteCount"] as? Int) ?? 0
            )
        } catch {
            if let ckError = error as? CKError {
                if ckError.code == .unknownItem {
                     #if DEBUG
                     print("🆕 [DiscoveryManager] Item not found (New Discovery): \(jan)")
                     #endif
                     return nil
                }
                #if DEBUG
                print("❌ [DiscoveryManager] CKError during check: \(ckError.code.rawValue) - \(ckError.localizedDescription)")
                #endif
            } else {
                #if DEBUG
                print("❌ [DiscoveryManager] Unknown Error during check: \(error)")
                #endif
            }
            return nil
        }
    }
    
    // MARK: - Check Discovery by Title
    func checkDiscoveryByTitle(title: String) async -> DiscoveryRecord? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return nil }
        
        #if DEBUG
        print("🔍 [DiscoveryManager] Checking discovery by title: \(cleanTitle)")
        #endif
        
        // Fetch recent records and filter client-side (same strategy as searchDiscoveries)
        let predicate = NSPredicate(value: true)
        let query = CKQuery(recordType: "DiscoveryItem", predicate: predicate)
        query.sortDescriptors = []
        
        do {
            let (results, _) = try await publicDB.records(matching: query, inZoneWith: nil, desiredKeys: nil, resultsLimit: 100)
            
            // Find best match by title similarity
            for (_, result) in results {
                guard let record = try? result.get() else { continue }
                let recordTitle = (record["title"] as? String) ?? ""
                
                // Exact match or close match
                if recordTitle.lowercased() == cleanTitle.lowercased() {
                    #if DEBUG
                    print("✅ [DiscoveryManager] Found exact title match: \(recordTitle)")
                    #endif
                    return DiscoveryRecord(
                        id: (record["janCode"] as? String) ?? record.recordID.recordName,
                        title: recordTitle,
                        maker: (record["maker"] as? String) ?? "Unknown",
                        scale: (record["scale"] as? String) ?? "",
                        series: (record["series"] as? String) ?? "",
                        grade: (record["grade"] as? String) ?? "",
                        discovererName: (record["discovererName"] as? String) ?? "Anonymous",
                        discoveredDate: (record["discoveredDate"] as? Date) ?? Date(),
                        imageAsset: record["imageAsset"] as? CKAsset,
                        isLocked: (record["isLocked"] as? Int) == 1,
                        voteCount: (record["voteCount"] as? Int) ?? 0
                    )
                }
            }
            
            #if DEBUG
            print("📭 [DiscoveryManager] No match found for title: \(cleanTitle)")
            #endif
            return nil
            
        } catch {
            #if DEBUG
            print("❌ [DiscoveryManager] Title check failed: \(error)")
            #endif
            return nil
        }
    }
    
    // MARK: - Local SwiftData Search (Fast, No CloudKit Errors)
    // MARK: - Local SwiftData Search (Fast, No CloudKit Errors)
    
    // NEW: Fetch ALL items for downstream token matching (CSVDataManager)
    func fetchAllCache(modelContext: ModelContext) -> [DiscoveryCache] {
        do {
            let descriptor = FetchDescriptor<DiscoveryCache>()
            return try modelContext.fetch(descriptor)
        } catch {
            #if DEBUG
            print("❌ [DiscoveryManager] Fetch all failed: \(error)")
            #endif
            return []
        }
    }

    // findAll: true -> Returns ALL matches (for CSV integration)
    // findAll: false -> Returns just the first/best match (legacy behavior)
    func searchLocalByTitle(title: String, modelContext: ModelContext, findAll: Bool = false) -> [DiscoveryCache] {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanTitle.isEmpty else { return [] }
        
        do {
            let descriptor = FetchDescriptor<DiscoveryCache>()
            let allCaches = try modelContext.fetch(descriptor)
            
            // Filter matches
            let matches = allCaches.filter { item in
                let itemTitle = item.title.lowercased()
                return itemTitle == cleanTitle || itemTitle.contains(cleanTitle) || cleanTitle.contains(itemTitle)
            }
            
            if !matches.isEmpty {
                 #if DEBUG
                 print("✅ [DiscoveryManager] Local cache hit: found \(matches.count) items for '\(cleanTitle)'")
                 #endif
                 if findAll {
                     return matches
                 } else {
                     // Return best match (exact > partial)
                     if let best = matches.first(where: { $0.title.lowercased() == cleanTitle }) {
                         return [best]
                     }
                     if let first = matches.first {
                         return [first]
                     }
                     return []
                 }
            }
            
            #if DEBUG
            print("📭 [DiscoveryManager] Local cache miss for: \(cleanTitle)")
            #endif
            // DEBUG: Print what WE DO HAVE
            for item in allCaches {
                #if DEBUG
                print("   💾 Cache content: '\(item.title)' (JAN: \(item.janCode))")
                #endif
            }
            return []
        } catch {
            #if DEBUG
            print("❌ [DiscoveryManager] Local search failed: \(error)")
            #endif
            return []
        }
    }
    
    // Convenience overload for legacy single-item return (Optional)
    func searchLocalByTitle(title: String, modelContext: ModelContext) -> DiscoveryCache? {
        return searchLocalByTitle(title: title, modelContext: modelContext, findAll: false).first
    }
    
    // MARK: - Local SwiftData Search by JAN (Exact Match)
    func searchLocalByJAN(jan: String, modelContext: ModelContext) -> DiscoveryCache? {
        let cleanJan = jan.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanJan.isEmpty else { return nil }
        
        do {
            // Predicate based lookup is most efficient
            let descriptor = FetchDescriptor<DiscoveryCache>(
                predicate: #Predicate { $0.janCode == cleanJan }
            )
            let results = try modelContext.fetch(descriptor)
            
            if let hit = results.first {
                #if DEBUG
                print("✅ [DiscoveryManager] Local JAN cache hit: \(cleanJan) -> '\(hit.title)'")
                #endif
                return hit
            } else {
                #if DEBUG
                print("📭 [DiscoveryManager] Local JAN cache miss for: \(cleanJan)")
                #endif
                return nil
            }
        } catch {
            #if DEBUG
            print("❌ [DiscoveryManager] Local JAN search failed: \(error)")
            #endif
            return nil
        }
    }
    
    // MARK: - Sync from CloudKit to Local Cache (Pagination Support)
    func syncFromCloudKit(modelContext: ModelContext) async -> Int {
        #if DEBUG
        print("🔄 [DiscoveryManager] Starting CloudKit sync (Full Fetch)...")
        #endif
        
        let predicate = NSPredicate(value: true)
        let query = CKQuery(recordType: "DiscoveryItem", predicate: predicate)
        query.sortDescriptors = []
        
        var syncCount = 0
        var cursor: CKQueryOperation.Cursor? = nil
        var isFetching = true
        
        // Loop until all pages are fetched
        while isFetching {
            do {
                let (results, nextCursor) = try await fetchBatch(query: query, cursor: cursor)
                
                // Process batch
                for (_, result) in results {
                    guard let record = try? result.get() else { continue }
                    processSyncedRecord(record, modelContext: modelContext)
                    syncCount += 1
                }
                
                // Prepare for next page
                cursor = nextCursor
                if cursor == nil {
                    isFetching = false
                    #if DEBUG
                    print("✅ [DiscoveryManager] Reached end of CloudKit results.")
                    #endif
                } else {
                    #if DEBUG
                    print("➡️ [DiscoveryManager] Fetching next page... (Total so far: \(syncCount))")
                    #endif
                }
                
            } catch {
                #if DEBUG
                print("❌ [DiscoveryManager] CloudKit sync failed at count \(syncCount): \(error)")
                #endif
                return syncCount // Return what we have so far
            }
        }
        
        try? modelContext.save()
        #if DEBUG
        print("✅ [DiscoveryManager] Full Sync Completed! Total items: \(syncCount)")
        #endif
        return syncCount
    }
    
    // Helper: Fetch a single batch
    private func fetchBatch(query: CKQuery, cursor: CKQueryOperation.Cursor?) async throws -> ([(CKRecord.ID, Result<CKRecord, Error>)], CKQueryOperation.Cursor?) {
        if let cursor = cursor {
            return try await publicDB.records(continuingMatchFrom: cursor, desiredKeys: nil, resultsLimit: 200)
        } else {
            return try await publicDB.records(matching: query, inZoneWith: nil, desiredKeys: nil, resultsLimit: 200)
        }
    }
    
    // Helper: Process individual record
    private func processSyncedRecord(_ record: CKRecord, modelContext: ModelContext) {
        let janCode = (record["janCode"] as? String) ?? record.recordID.recordName
        
        // Check if already in cache
        let descriptor = FetchDescriptor<DiscoveryCache>(
            predicate: #Predicate { $0.janCode == janCode }
        )
        let existing = try? modelContext.fetch(descriptor)
        
        if let existingCache = existing?.first {
            // Update existing
            existingCache.title = (record["title"] as? String) ?? existingCache.title
            existingCache.maker = (record["maker"] as? String) ?? existingCache.maker
            existingCache.scale = (record["scale"] as? String) ?? existingCache.scale
            existingCache.series = (record["series"] as? String) ?? existingCache.series
            existingCache.grade = (record["grade"] as? String) ?? existingCache.grade
            existingCache.discovererName = (record["discovererName"] as? String) ?? existingCache.discovererName
            existingCache.discoveredDate = (record["discoveredDate"] as? Date) ?? existingCache.discoveredDate
            existingCache.isLocked = (record["isLocked"] as? Int) == 1
            existingCache.voteCount = (record["voteCount"] as? Int) ?? existingCache.voteCount
            existingCache.lastSyncDate = Date()
        } else {
            // Create new cache entry
            let newCache = DiscoveryCache(
                janCode: janCode,
                title: (record["title"] as? String) ?? "Unknown",
                maker: (record["maker"] as? String) ?? "Unknown",
                scale: (record["scale"] as? String) ?? "",
                series: (record["series"] as? String) ?? "",
                grade: (record["grade"] as? String) ?? "",
                discovererName: (record["discovererName"] as? String) ?? "Anonymous",
                discoveredDate: (record["discoveredDate"] as? Date) ?? Date(),
                isLocked: (record["isLocked"] as? Int) == 1,
                voteCount: (record["voteCount"] as? Int) ?? 0,
                lastSyncDate: Date()
            )
            modelContext.insert(newCache)
        }
    }
    
    // MARK: - Search
    func searchDiscoveries(keyword: String) async -> [DiscoveryRecord] {
        // Sanitize
        let cleanKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKeyword.isEmpty else { return [] }
        
        #if DEBUG
        print("🔍 [DiscoveryManager] Fetching recent items for client-side filtering (Keyword: \(cleanKeyword))")
        #endif
        
        // Fallback Strategy:
        // CloudKit text search/sort often fails without specific indexing.
        // We fetch arbitrary 100 items (Schema limitation) and filter them client-side.
        // Removed sorting to strictly avoid 'not queryable' errors.
        let predicate = NSPredicate(value: true)
        let query = CKQuery(recordType: "DiscoveryItem", predicate: predicate)
        query.sortDescriptors = []
        
        do {
            let (results, _) = try await publicDB.records(matching: query, inZoneWith: nil, desiredKeys: nil, resultsLimit: 100)
            let records = results.compactMap { _, result -> DiscoveryRecord? in
                guard let record = try? result.get() else { return nil }
                 return DiscoveryRecord(
                    id: (record["janCode"] as? String) ?? record.recordID.recordName,
                    title: (record["title"] as? String) ?? "Unknown",
                    maker: (record["maker"] as? String) ?? "Unknown",
                    scale: (record["scale"] as? String) ?? "",
                    series: (record["series"] as? String) ?? "",
                    grade: (record["grade"] as? String) ?? "",
                    discovererName: (record["discovererName"] as? String) ?? "Anonymous",
                    discoveredDate: (record["discoveredDate"] as? Date) ?? Date(),
                    imageAsset: record["imageAsset"] as? CKAsset,
                    isLocked: (record["isLocked"] as? Int) == 1,
                    voteCount: (record["voteCount"] as? Int) ?? 0
                )
            }
            
            // Client-Side Filter
            // Split keyword into tokens
            let tokens = cleanKeyword.components(separatedBy: .whitespacesAndNewlines).filter { $0.count >= 2 }
            guard !tokens.isEmpty else { return [] }
            
            // Return items where Title contains ANY significant token
            let matches = records.filter { rec in
                let title = rec.title.lowercased()
                return tokens.contains { token in 
                    title.contains(token.lowercased()) 
                }
            }
            
            #if DEBUG
            print("✅ [DiscoveryManager] Found \(matches.count) matches via client-side filter.")
            #endif
            return matches
            
        } catch {
            #if DEBUG
            print("❌ [DiscoveryManager] Search failed: \(error)")
            #endif
            return []
        }
    }
    
    // MARK: - Register New Discovery
    func registerDiscovery(jan: String, title: String, maker: String, scale: String, series: String, grade: String, imageData: Data?) async throws {
         #if DEBUG
         print("🚀 [DiscoveryManager] Attempting to register: \(jan)")
         #endif
        
        guard !jan.isEmpty else {
            #if DEBUG
            print("⚠️ [DiscoveryManager] JAN is empty, skipping discovery registration.")
            #endif
            return
        }
        
        // Use JAN as ID
        let recordID = CKRecord.ID(recordName: jan)
        let record = CKRecord(recordType: "DiscoveryItem", recordID: recordID)
        
        record["janCode"] = jan
        record["title"] = title
        record["maker"] = maker
        record["scale"] = scale
        record["series"] = series
        record["grade"] = grade
        record["discovererName"] = UserDefaults.standard.string(forKey: "pilotName") ?? "COMMANDER"
        record["discoveredDate"] = Date()
        record["voteCount"] = 1 // Self-vote
        
        if let data = imageData {
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
            try? data.write(to: tempURL)
            record["imageAsset"] = CKAsset(fileURL: tempURL)
        }
        
        do {
            _ = try await publicDB.save(record)
            #if DEBUG
            print("✅ [DiscoveryManager] Successfully registered: \(jan)")
            #endif
        } catch {
            if let ckError = error as? CKError {
                if ckError.code == .serverRecordChanged {
                    #if DEBUG
                    print("⚠️ [DiscoveryManager] Already exists (Conflict): \(jan)")
                    #endif
                    // Likely someone else registered it. Try to update?
                    // For now, silent ignore or we can try calling updateDiscovery?
                    return
                }
                #if DEBUG
                print("❌ [DiscoveryManager] Save Failed: \(ckError.code.rawValue) - \(ckError.localizedDescription)")
                #endif
            } else {
                #if DEBUG
                print("❌ [DiscoveryManager] Save Failed (Unknown): \(error)")
                #endif
            }
            throw error
        }
    }
    
    // MARK: - Update Discovery (Correction)
    func updateDiscovery(jan: String, title: String, maker: String, scale: String, grade: String) async throws {
        #if DEBUG
        print("🛠️ [DiscoveryManager] Updating discovery for: \(jan)")
        #endif
        let recordID = CKRecord.ID(recordName: jan)
        
        do {
            let record = try await publicDB.record(for: recordID)
            
            // ✅ Lock Check: Prevent editing if verified
            if let isLocked = record["isLocked"] as? Int, isLocked == 1 {
                #if DEBUG
                print("🔒 [DiscoveryManager] Validated Record is Locked. Edit rejected.")
                #endif
                throw CKError(.serverRecordChanged) // Or custom error
            }

            // ✅ Vandalism Protection & Typo Fix Strategy
            // 1. Allow overwriting non-empty values (to fix typos like "Gundm" -> "Gundam")
            // 2. Prevent overwriting with empty/Unknown (to prevent data loss)
            // 3. Backup old values (to allow revert if "Gundam" -> "Gundm" happens)
            
            var hasChanges = false
            
            if !title.isEmpty, (record["title"] as? String) != title {
                record["backup_title"] = record["title"] // Save history
                record["title"] = title
                hasChanges = true
            }
            
            // Maker Logic: Allow update if new is NOT Unknown, OR if old IS Unknown (filling blank)
            if !maker.isEmpty, maker != "Unknown" {
                if (record["maker"] as? String) != maker {
                    record["backup_maker"] = record["maker"]
                    record["maker"] = maker
                    hasChanges = true
                }
            }
            
            if !scale.isEmpty, (record["scale"] as? String) != scale {
                record["backup_scale"] = record["scale"]
                record["scale"] = scale
                hasChanges = true
            }
            
            if !grade.isEmpty, (record["grade"] as? String) != grade {
                record["backup_grade"] = record["grade"]
                record["grade"] = grade
                hasChanges = true
            }
            
            if hasChanges {
                // Audit Trail
                let editor = UserDefaults.standard.string(forKey: "pilotName") ?? "COMMANDER"
                record["lastEditorName"] = editor
                record["lastEditedDate"] = Date()
                
                _ = try await publicDB.save(record)
                #if DEBUG
                print("✅ [DiscoveryManager] Successfully corrected: \(jan) by \(editor)")
                #endif
            } else {

                #if DEBUG
                print("⚠️ [DiscoveryManager] No changes needed for: \(jan)")
                #endif
            }
            
        } catch {
            #if DEBUG
            print("❌ [DiscoveryManager] Update failed: \(error.localizedDescription)")
            #endif
            throw error
        }
    }
    
    // MARK: - Auto-Fill Blanks (Non-Destructive Update)
    func fillBlanks(jan: String, title: String?, maker: String?, scale: String?, series: String?, grade: String?) async {
        #if DEBUG
        print("🧩 [DiscoveryManager] Attempting to auto-fill blanks for: \(jan)")
        #endif
        let recordID = CKRecord.ID(recordName: jan)
        
        do {
            let record = try await publicDB.record(for: recordID)
            var hasChanges = false
            
            // Only update if Record value is empty AND we have a value
            if let t = title, !t.isEmpty, (record["title"] as? String)?.isEmpty ?? true {
                record["title"] = t; hasChanges = true
            }
            if let m = maker, !m.isEmpty, (record["maker"] as? String)?.isEmpty ?? true {
                record["maker"] = m; hasChanges = true
            }
            if let s = scale, !s.isEmpty, (record["scale"] as? String)?.isEmpty ?? true {
                record["scale"] = s; hasChanges = true
            }
            if let ser = series, !ser.isEmpty, (record["series"] as? String)?.isEmpty ?? true {
                record["series"] = ser; hasChanges = true
            }
            if let g = grade, !g.isEmpty, (record["grade"] as? String)?.isEmpty ?? true {
                record["grade"] = g; hasChanges = true
            }
            
            if hasChanges {
                let editor = UserDefaults.standard.string(forKey: "pilotName") ?? "COMMANDER"
                record["lastEditorName"] = editor // Mark who filled the blanks
                // Don't update lastEditedDate for simple blank fills to keep original discovery date dominant? 
                // Actually, updating date is fine.
                _ = try await publicDB.save(record)
                #if DEBUG
                print("✅ [DiscoveryManager] Auto-filled blanks for: \(jan)")
                #endif
            }
        } catch {
            #if DEBUG
            print("⚠️ [DiscoveryManager] Fill blanks failed (ignoring): \(error)")
            #endif
        }
    }
    
    // MARK: - Voting & Verification (Locking System)

    /// 投票済みJANコードセット（UserDefaults で端末ごとに保持）
    private var votedJANs: Set<String> {
        get {
            let arr = UserDefaults.standard.stringArray(forKey: "votedDiscoveryJANs") ?? []
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue), forKey: "votedDiscoveryJANs")
        }
    }

    func voteDiscovery(jan: String) async throws -> Bool {
        // 重複投票チェック
        guard !votedJANs.contains(jan) else {
            #if DEBUG
            print("⚠️ [DiscoveryManager] Already voted for: \(jan). Skipping.")
            #endif
            let recordID = CKRecord.ID(recordName: jan)
            if let record = try? await publicDB.record(for: recordID) {
                return (record["isLocked"] as? Int) == 1
            }
            return false
        }

        let recordID = CKRecord.ID(recordName: jan)

        do {
            let record = try await publicDB.record(for: recordID)

            // Increment Vote
            let currentVotes = (record["voteCount"] as? Int) ?? 0
            let newVotes = currentVotes + 1
            record["voteCount"] = newVotes

            // Check Locking Threshold (3 votes)
            if newVotes >= 3 {
                record["isLocked"] = 1
                record["verifiedDate"] = Date()
                #if DEBUG
                print("🔒 [DiscoveryManager] Record reached verification threshold! LOCKED.")
                #endif
            }

            _ = try await publicDB.save(record)

            // 投票済みとして記録
            var voted = votedJANs
            voted.insert(jan)
            votedJANs = voted

            #if DEBUG
            print("✅ [DiscoveryManager] Voted. Count: \(newVotes)")
            #endif
            return (record["isLocked"] as? Int) == 1

        } catch {
            #if DEBUG
            print("❌ [DiscoveryManager] Vote failed: \(error)")
            #endif
            throw error
        }
    }
    
    // MARK: - Reputation Check (Vandalism Protection)
    func checkEditPermission() async -> Bool {
        let name = UserDefaults.standard.string(forKey: "pilotName") ?? "COMMANDER"
        #if DEBUG
        print("🕵️ [DiscoveryManager] Checking reputation for: \(name)")
        #endif
        
        let predicate = NSPredicate(format: "discovererName == %@", name)
        let query = CKQuery(recordType: "DiscoveryItem", predicate: predicate)
        query.sortDescriptors = [NSSortDescriptor(key: "discoveredDate", ascending: false)]
        
        do {
            // Optimization: Fetch only 3 items to verify status
            let (matchResults, _) = try await publicDB.records(matching: query, inZoneWith: nil, desiredKeys: ["discovererName"], resultsLimit: 3)
            let count = matchResults.count
            #if DEBUG
            print("🕵️ [DiscoveryManager] Found \(count) discoveries by user.")
            #endif
            
            // Threshold: Must have discovered at least 1 item (or 3 as requested) to edit others
            return count >= 1 // Start lenient: 1 discovery allows editing. Increase to 3 if needed.
        } catch {
            #if DEBUG
            print("❌ [DiscoveryManager] Permission check failed: \(error)")
            #endif
            return false
        }
    }
    
    // MARK: - Unique Username System
    func reserveUserName(_ name: String) async -> Bool {
        // Normalize name: Uppercase to avoid case variants
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !normalized.isEmpty else { return false }
        
        let recordID = CKRecord.ID(recordName: normalized)
        let record = CKRecord(recordType: "UniqueUser", recordID: recordID)
        record["display"] = name // Store original display name if needed
        
        do {
            _ = try await publicDB.save(record)
            #if DEBUG
            print("✅ [DiscoveryManager] Username reserved: \(normalized)")
            #endif
            return true
        } catch {
            if let ckError = error as? CKError {
                if ckError.code == .serverRecordChanged {
                    // Already exists. Check ownership.
                    // To check ownership, we need to fetch the existing record and check 'creatorUserRecordID'
                    // For now, let's assume if it exists, it's TAKEN (unless we implement full auth check).
                    // Simple "First Come First Served".
                    #if DEBUG
                    print("⚠️ [DiscoveryManager] Username taken: \(normalized)")
                    #endif
                    
                    // Optional: If I own it, return true.
                    // But checking ownership requires a fetch.
                    return await verifyOwnership(of: recordID)
                }
            }
            #if DEBUG
            print("❌ [DiscoveryManager] Username reservation failed: \(error)")
            #endif
            return false
        }
    }
    
    private func verifyOwnership(of recordID: CKRecord.ID) async -> Bool {
        do {
            let record = try await publicDB.record(for: recordID)
            // If the record was created by THIS user, then it's fine.
            if let creator = record.creatorUserRecordID,
               let myID = try? await container.userRecordID(),
               creator.recordName == myID.recordName {
                #if DEBUG
                print("✅ [DiscoveryManager] User already owns this name.")
                #endif
                return true
            }
        } catch {
            #if DEBUG
            print("❌ [DiscoveryManager] Ownership check failed: \(error)")
            #endif
        }
        return false
    }
    
    // MARK: - Fetch Rankings
    func fetchRankings() async {
        // This requires aggregation which isn't directly supported in simple CKQuery.
        // For V1, we might just fetch recent discoveries or need a separate "DiscovererStats" record type.
        // Skipping complex ranking logic for now to focus on registration flow.
    }
}
