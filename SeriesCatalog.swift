//
//  SeriesCatalog.swift
//  Plalog
//
//  カタログのシリーズ名の整理（重複の統合・ジャンル分け・絞り込み検索）
//

import Foundation

/// シリーズ選択画面に出す1件分
struct SeriesOption: Identifiable {
    let name: String
    let count: Int
    var id: String { name }
}

/// シリーズ選択画面の見出し単位（表示順）
nonisolated enum SeriesGroup: Int, CaseIterable, Identifiable {
    case gundamUC
    case gundamAnother
    case gundamOther
    case kitOriginal
    case animeTokusatsu
    case game
    case other

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .gundamUC: return "ガンダム（宇宙世紀）"
        case .gundamAnother: return "ガンダム（SEED・00・Wなど）"
        case .gundamOther: return "ガンダム（ビルド・SD・その他）"
        case .kitOriginal: return "メーカーオリジナル"
        case .animeTokusatsu: return "アニメ・漫画・特撮"
        case .game: return "ゲーム"
        case .other: return "その他"
        }
    }

    /// 名前に含まれていなくてもヒットさせたい語
    /// （例:「ガンダム」で U.C.HARD GRAPH や ADVANCE OF Z も出す）
    fileprivate var keywords: String {
        switch self {
        case .gundamUC: return "ガンダム GUNDAM ガンプラ 宇宙世紀"
        case .gundamAnother, .gundamOther: return "ガンダム GUNDAM ガンプラ"
        default: return ""
        }
    }
}

nonisolated enum SeriesCatalog {

    // MARK: - 重複の統合

    /// 表記ゆれ・コラボ品で2つの名前が連結されたもの → 代表名。
    /// CSVはGitHub Releaseからも配信されるため、CSV側ではなく読み込み時に統合する。
    private static let aliases: [String: String] = [
        "機動戦士ガンダムシルエットフォーミュラ91": "機動戦士ガンダム シルエットフォーミュラ91",
        "機動戦士ガンダムSEEDシリーズ": "機動戦士ガンダムSEED",
        "ガンダムビルドダイバーズ": "ガンダムビルドシリーズ",
        "SDガンダム BB戦士": "SDガンダムシリーズ",
        "創彩少女庭園フレームアームズ・ガール": "創彩少女庭園",
        "フレームアームズ・ガールメガミデバイス": "フレームアームズ・ガール",
        "フレームアームズ・ガールMARUTTOYS": "フレームアームズ・ガール",
        "フレームアームズ・ガールファンタシースターオンライン２": "フレームアームズ・ガール",
        "フレームアームズ・ガールアサルトリリィ": "フレームアームズ・ガール",
        "フレームアームズ・ガールヘキサギア": "フレームアームズ・ガール",
        "フレームミュージック・ガール初音ミク": "フレームミュージック・ガール",
        "フレームミュージック・ガール初音ミクMARUTTOYS": "フレームミュージック・ガール",
        "初音ミクフレームアームズ": "フレームアームズ",
        "陸上自衛隊07式戦車 なっちん装甲騎兵ボトムズ": "陸上自衛隊07式戦車 なっちん",
        "DANBOARDよつばと！": "よつばと！",
        "BORDER BREAK（PS4R版）": "BORDER BREAK",
        "『ACE COMBAT』シリーズ": "ACE COMBAT",
        "『ロックマン』シリーズ": "ロックマン",
    ]

    static func canonicalName(_ raw: String) -> String {
        aliases[raw] ?? raw
    }

    // MARK: - ジャンル分け

    /// ガンダムは作品の並びに馴染みがあるため、この配列の順で表示する
    private static let gundamUC = [
        "機動戦士ガンダム",
        "機動戦士ガンダム THE ORIGIN",
        "機動戦士ガンダムMSV",
        "機動戦士ガンダム 第08MS小隊",
        "機動戦士ガンダム0080 ポケットの中の戦争",
        "機動戦士ガンダム MS IGLOO",
        "機動戦士ガンダム サンダーボルト",
        "機動戦士ガンダム 復讐のレクイエム",
        "機動戦士ガンダム外伝",
        "機動戦士ガンダム外伝 THE BLUE DESTINY",
        "U.C.HARD GRAPH",
        "機動戦士ガンダム0083 STARDUST MEMORY",
        "ADVANCE OF Z ティターンズの旗のもとに",
        "機動戦士Zガンダム",
        "機動戦士ガンダム：銀灰の幻影",
        "ガンダム・センチネル",
        "機動戦士ガンダムZZ",
        "機動戦士ムーンガンダム",
        "機動戦士ガンダム 逆襲のシャア",
        "機動戦士ガンダムUC",
        "機動戦士ガンダムNT",
        "機動戦士ガンダム 閃光のハサウェイ",
        "機動戦士ガンダムF90",
        "機動戦士ガンダム シルエットフォーミュラ91",
        "機動戦士ガンダムF91",
        "機動戦士クロスボーン・ガンダム",
        "機動戦士Vガンダム",
    ]

    private static let gundamAnother = [
        "機動武闘伝Gガンダム",
        "新機動戦記ガンダムW",
        "新機動戦記ガンダムW Endless Waltz",
        "機動新世紀ガンダムX",
        "∀ガンダム",
        "機動戦士ガンダムSEED",
        "機動戦士ガンダムSEED ASTRAY",
        "機動戦士ガンダムSEED DESTINY",
        "機動戦士ガンダムSEED C.E.73 STARGAZER",
        "機動戦士ガンダムSEED FREEDOM",
        "機動戦士ガンダム00",
        "機動戦士ガンダム00V",
        "機動戦士ガンダムAGE",
        "ガンダム Gのレコンギスタ",
        "機動戦士ガンダム 鉄血のオルフェンズ",
        "機動戦士ガンダム 鉄血のオルフェンズ ウルズハント",
        "機動戦士ガンダム 水星の魔女",
        "機動戦士Gundam GQuuuuuuX",
    ]

    private static let gundamOther = [
        "ガンダムビルドシリーズ",
        "模型戦士ガンプラビルダーズ ビギニングG",
        "SDガンダムシリーズ",
        "機動戦士ガンダム EXTREME VS.",
        "GUNDAM FACTORY YOKOHAMA",
        "GUNDAM NEXT FUTURE PAVILION",
        "Figure-rise Standard",
        "ガンプラ周辺グッズ/オプション",
        // 作品名ではなく、複数作品のキットが混在している分類
        "Universal Century",
    ]

    /// 名前の一部で判定する（上から順に最初に一致したもの）
    private static let partialRules: [(SeriesGroup, [String])] = [
        (.kitOriginal, [
            "フレームアームズ", "フレームミュージック", "ヘキサギア", "メガミデバイス", "創彩少女庭園",
            "無限邂逅メガロマリア", "アルカナディア", "MARUTTOYS", "エヴォロイド", "フォルムアームズ",
            "なっちん", "ティタノマキア", "将魂姫", "rosado Project", "島田フミカネ", "超限零点",
            "ボークスオリジナル", "IMS", "SWS",
        ]),
        (.game, [
            "ARMORED CORE", "スーパーロボット大戦", "ホイホイさん", "マブラヴ", "シュヴァルツェスマーケン",
            "ロックマン", "アリス・ギア・アイギス", "メダロット", "ファンタシースター", "PHANTASY STAR",
            "BORDER BREAK", "武装神姫", "ACE COMBAT", "斑鳩", "ZONE OF THE ENDERS", "フロントミッション",
            "DEATH STRANDING", "コジマプロダクション", "装甲娘", "世界樹の迷宮", "メタルギア", "Star Citizen",
            "ゼノサーガ", "ゼノブレイド", "レイストーム", "星と翼のパラドクス", "ワルキューレの伝説",
            "怒首領蜂", "交錯戦線", "艦隊これくしょん", "Fate/stay night", "星のカービィ",
        ]),
        (.animeTokusatsu, [
            "ゾイド", "勇者", "ヱヴァンゲリヲン", "エヴァンゲリオン", "パトレイバー", "トランスフォーマー",
            "よつばと！", "ニャンボー", "キャシャーン", "フルメタル・パニック", "ボトムズ", "ベルゼルガ",
            "シドニアの騎士", "マジェスティックプリンス", "ナディア", "ブレイクブレイド", "攻殻機動隊",
            "ゴジラ", "ゲッターロボ", "Zナイト", "ガンヘッド", "ラインバレル", "WONDER WOMAN",
            "トップをねらえ", "ライジンオー", "アルドノア・ゼロ", "ウルトラマン", "ULTRAMAN",
            "キャプテン・アース", "イカ娘", "進撃の巨人", "遊☆戯☆王", "ダンクーガ", "Z.O.E", "ナデシコ",
            "戦隊レッド", "マジンカイザー", "ファイブスター物語", "鉄人28号", "松本零士", "女神さまっ",
            "ドラえもん", "名探偵コナン", "NARUTO", "ドラゴンボール", "仮面ライダー", "Ultraman",
            "スター・ウォーズ",
        ]),
    ]

    static func group(for name: String) -> SeriesGroup {
        if gundamUC.contains(name) { return .gundamUC }
        if gundamAnother.contains(name) { return .gundamAnother }
        if gundamOther.contains(name) { return .gundamOther }
        for (group, parts) in partialRules where parts.contains(where: name.contains) {
            return group
        }
        // 今後カタログに追加された未知のガンダム作品
        if name.contains("ガンダム") || name.localizedCaseInsensitiveContains("GUNDAM") { return .gundamOther }
        return .other
    }

    // MARK: - 絞り込み

    /// 正式名だけでは探しにくい作品の読み・略称（pattern は正規表現）
    private static let readings: [(pattern: String, words: String)] = [
        ("SEED", "シード 種"),
        ("SEED DESTINY", "デスティニー 種死"),
        ("FREEDOM", "フリーダム"),
        ("ガンダム00(V|$)", "ダブルオー OO"),
        ("ガンダムW", "ウイング ウィング"),
        ("Endless Waltz", "EW エンドレスワルツ"),
        ("ガンダムUC", "ユニコーン"),
        ("ガンダムNT", "ナラティブ"),
        ("ガンダムZZ", "ダブルゼータ"),
        ("機動戦士Z", "ゼータ"),
        ("機動戦士V", "ビクトリー ヴィクトリー"),
        ("∀", "ターンエー"),
        ("ガンダムAGE", "エイジ"),
        ("逆襲のシャア", "逆シャア CCA"),
        ("THE ORIGIN", "オリジン"),
        ("MS IGLOO", "イグルー"),
        ("EXTREME VS", "エクストリームバーサス エクバ"),
        ("NARUTO", "ナルト"),
        ("Ultraman", "ウルトラマン"),
        ("GQuuuuuuX", "ジークアクス"),
        ("Universal Century", "宇宙世紀"),
        ("ARMORED CORE", "アーマードコア AC"),
        ("ACE COMBAT", "エースコンバット"),
        ("BORDER BREAK", "ボーダーブレイク"),
        ("DEATH STRANDING", "デスストランディング デススト"),
        ("PHANTASY STAR", "ファンタシースター"),
        ("ヱヴァンゲリヲン", "エヴァンゲリオン"),
        ("ファイブスター物語", "FSS"),
        ("IMS", "ファイブスター物語 FSS"),
        ("よつばと！", "ダンボー DANBOARD"),
        ("フレームミュージック", "初音ミク"),
    ]

    /// 大文字小文字・全角半角・ひらがなカタカナ・区切り記号の違いを無視するための正規化
    static func normalize(_ text: String) -> String {
        let folded = text.precomposedStringWithCompatibilityMapping.lowercased()
        let kana = folded.applyingTransform(.hiraganaToKatakana, reverse: false) ?? folded
        return String(kana.filter { !$0.isWhitespace && !"・-‐.:！!『』".contains($0) })
    }

    /// 空白区切りの全ての語に一致するか。空の検索語は常に一致。
    static func matches(_ name: String, query: String) -> Bool {
        let tokens = query.split(whereSeparator: \.isWhitespace)
            .map { normalize(String($0)) }
            .filter { !$0.isEmpty }
        if tokens.isEmpty { return true }

        // 語をまたいだ誤ヒットを防ぐため、連結せず語ごとに照合する
        var targets = [name]
        targets += group(for: name).keywords.split(separator: " ").map(String.init)
        for reading in readings where name.range(of: reading.pattern, options: .regularExpression) != nil {
            targets += reading.words.split(separator: " ").map(String.init)
        }
        let normalized = targets.map(normalize)
        return tokens.allSatisfy { token in normalized.contains { $0.contains(token) } }
    }

    /// ジャンルごとに分け、見出し内の並びを整える
    static func sections(from options: [SeriesOption], query: String) -> [(group: SeriesGroup, options: [SeriesOption])] {
        let hits = options.filter { matches($0.name, query: query) }
        let grouped = Dictionary(grouping: hits) { group(for: $0.name) }
        let order = Dictionary(uniqueKeysWithValues:
            (gundamUC + gundamAnother + gundamOther).enumerated().map { ($1, $0) })

        return SeriesGroup.allCases.compactMap { group in
            guard let items = grouped[group] else { return nil }
            let sorted = items.sorted { a, b in
                let ia = order[a.name] ?? .max
                let ib = order[b.name] ?? .max
                if ia != ib { return ia < ib }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
            return (group, sorted)
        }
    }
}
