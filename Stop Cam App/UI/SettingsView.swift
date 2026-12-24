import SwiftUI

/// 撮影設定・オニオンスキン色彩調整・AI設定画面
struct SettingsView: View {
    @Binding var showGrid: Bool
    @Binding var showOnionSkin: Bool
    @Binding var useAISubjectOnly: Bool
    @Binding var onionOpacity: Double
    @Binding var onionSaturation: Double
    @Binding var onionBrightness: Double
    @Binding var onionTint: OnionTintOption

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                // ガイド設定
                Section("撮影ガイド") {
                    Toggle("グリッド線（縦横2本）", isOn: $showGrid)
                    Toggle("前フレーム表示（オニオンスキン）", isOn: $showOnionSkin)
                }

                // AI設定
                Section {
                    Toggle("AI 被写体のみ前フレーム", isOn: $useAISubjectOnly)
                } header: {
                    Text("AI 機能（オフライン動作）")
                } footer: {
                    Text("オンにすると、前フレームの背景を自動で取り除き、被写体だけを半透明で重ねて表示します。")
                }

                // 前フレームの色彩設定
                Section("前フレームの色彩・透明度") {
                    // 色味プリセット
                    VStack(alignment: .leading, spacing: 10) {
                        Text("カラーフィルター")
                            .font(.subheadline)
                        Picker("カラーフィルター", selection: $onionTint) {
                            ForEach(OnionTintOption.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.vertical, 4)

                    // 透明度
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("濃さ（不透明度）")
                            Spacer()
                            Text("\(Int(onionOpacity * 100))%")
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $onionOpacity, in: 0.05...0.85)
                            .tint(.yellow)
                    }

                    // 彩度
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("彩度（色の鮮やかさ）")
                            Spacer()
                            Text(onionTint == .mono ? "モノクロ固定" : "\(Int(onionSaturation * 100))%")
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $onionSaturation, in: 0.0...2.0)
                            .tint(.yellow)
                            .disabled(onionTint == .mono)
                    }

                    // 明るさ
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("明るさ")
                            Spacer()
                            Text(String(format: "%+.0f%%", onionBrightness * 100))
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $onionBrightness, in: -0.4...0.4)
                            .tint(.yellow)
                    }
                }

                // リセット
                Section {
                    Button("色彩設定を初期値に戻す", role: .destructive) {
                        onionOpacity = 0.4
                        onionSaturation = 1.0
                        onionBrightness = 0.0
                        onionTint = .none
                    }
                }

                // アプリ署名（有効期限）
                Section {
                    if let info = ProvisioningProfileInfo.current() {
                        HStack {
                            Text("署名期限まで")
                            Spacer()
                            Text(info.detailedRemainingText)
                                .fontWeight(.bold)
                                .foregroundColor(info.isExpiringSoon ? .orange : .primary)
                        }
                        HStack {
                            Text("有効期限日時")
                            Spacer()
                            Text(info.formattedExpirationDate)
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                    } else {
                        Text("署名情報を取得できませんでした")
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Text("アプリの署名（7日間制限）")
                } footer: {
                    Text("期限が切れる前に Mac の Xcode で Clean Build Folder（Cmd+Shift+K）→ Run（Cmd+R）を行うと、さらに7日間延長できます。")
                }
            }
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完了") { dismiss() }
                }
            }
        }
    }
}
