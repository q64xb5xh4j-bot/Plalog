import SwiftUI

struct WelcomeOverlay: View {
    @Binding var isPresented: Bool
    @ObservedObject private var themeManager = ThemeManager.shared

    var body: some View {
        ZStack {
            Color.black.opacity(0.88)
                .ignoresSafeArea()

            VStack(spacing: 32) {
                Spacer()

                // アイコン
                VStack(spacing: 12) {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [themeManager.currentTheme.mainColor, themeManager.currentTheme.mainColor.opacity(0.6)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .shadow(color: themeManager.currentTheme.mainColor.opacity(0.5), radius: 16)

                    Text("PLALOG へようこそ")
                        .font(.system(size: 22, weight: .black, design: .monospaced))
                        .foregroundStyle(.white)
                        .tracking(2)
                }

                // 説明
                VStack(spacing: 20) {
                    infoRow(
                        icon: "gift.fill",
                        color: .green,
                        title: "無料プランで始められます",
                        desc: "最初の10件まで無料で登録できます。"
                    )
                    infoRow(
                        icon: "square.stack.3d.up.fill",
                        color: themeManager.currentTheme.mainColor,
                        title: "気に入ったらアンロック",
                        desc: "アプリ内課金で登録数無制限・全機能を解放できます。"
                    )
                    infoRow(
                        icon: "checkmark.seal.fill",
                        color: .yellow,
                        title: "いつでもアップグレード可能",
                        desc: "設定画面のSTOREからいつでもプランを確認・変更できます。"
                    )
                }
                .padding(.horizontal, 32)

                Spacer()

                // ボタン
                Button(action: {
                    LocalHaptics.select()
                    withAnimation(.easeOut(duration: 0.3)) {
                        isPresented = false
                    }
                }) {
                    Text("はじめる")
                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(themeManager.currentTheme.mainColor)
                        .clipShape(Capsule())
                        .shadow(color: themeManager.currentTheme.mainColor.opacity(0.5), radius: 10, y: 4)
                }
                .buttonStyle(ScaleButtonStyle())
                .padding(.horizontal, 40)
                .padding(.bottom, 48)
            }
        }
    }

    private func infoRow(icon: String, color: Color, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(color.opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Text(desc)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
    }
}
