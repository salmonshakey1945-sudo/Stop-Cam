# StopCam — Xcode セットアップ手順

## 前提
- Mac に **Xcode**（無料）がインストール済みであること
- 無料 Apple ID で Xcode にサインイン済みであること（Xcode > Settings > Accounts）
- iPad が USB で Mac に接続済みであること

---

## 1. Xcode でプロジェクトを新規作成する

```
Xcode を起動
→ File > New > Project
→ iOS タブ → "App" を選択 → Next
→ 以下を入力：
     Product Name : StopCam
     Team         : 自分の Apple ID（個人チーム）
     Bundle ID    : com.yourname.stopcam  ← 任意の一意な名前
     Interface    : SwiftUI
     Language     : Swift
→ 保存先を選んで Create
```

---

## 2. ソースファイルを追加する

プロジェクト作成直後に `ContentView.swift` が生成されていますが、
このリポジトリのファイルに差し替えます。

### 手順

1. Finder でこのフォルダ（`StopCam/`）をコピーする
2. Xcode の左側ファイルツリーで `StopCam`（ターゲットフォルダ）を右クリック
   → "Add Files to StopCam…"
3. 以下のフォルダ・ファイルをまとめて選択して追加：
   - `App/StopCamApp.swift`
   - `App/ProvisioningProfileInfo.swift`
   - `Camera/CameraViewModel.swift`
   - `Camera/CameraPreviewView.swift`
   - `Camera/OnionSkinOverlay.swift`
   - `Camera/GridOverlay.swift`
   - `Camera/FocusIndicatorView.swift`
   - `Frames/SceneModel.swift`
   - `Frames/FrameStore.swift`
   - `Frames/FrameGridView.swift`
   - `Frames/FrameDetailScrubberView.swift`
   - `Frames/FrameDrawingEditorView.swift`
   - `Frames/SceneListView.swift`
   - `Photos/PhotoLibraryManager.swift`
   - `Export/VideoExporter.swift`
   - `Export/VideoExportView.swift`
   - `AI/SubjectMaskGenerator.swift`
   - `AI/MotionGuideManager.swift`
   - `AI/MotionGuideOverlay.swift`
   - `AI/MotionGuideSetupView.swift`
   - `UI/MainView.swift`
   - `UI/SettingsView.swift`

4. 自動生成された `ContentView.swift` と、`App` フォルダの外にある `StopCamApp.swift` を削除（右クリック → Delete → Move to Trash）

---

## 3. Info タブに権限を追加する

`TARGETS > StopCam > Info` タブの `Custom iOS Target Properties` に、以下の **3 つ** のキーを追加する：

| Key | Value |
|-----|-------|
| `NSCameraUsageDescription` | ストップモーション撮影に使用します |
| `NSPhotoLibraryAddUsageDescription` | 撮影したフレームを写真アプリに保存します |
| `NSPhotoLibraryUsageDescription` | 「StopCam」アルバムに写真を整理・保存するために使用します |

---

## 4. Minimum Deployments と Signing を設定する

```
左側ツリーで "StopCam"（プロジェクトルート）をクリック
→ TARGETS > StopCam > General タブ
   Minimum Deployments を「17.0」に設定

→ Signing & Capabilities タブ
   Team: 自分の Apple ID チームを選択
   Bundle Identifier が赤くなる場合は「com.自分の名前.StopCam」のように一意の名前に変更
```

---

## 5. iPad にインストールして動作確認する

```
Xcode 上部のターゲット選択（デバイス選択）で自分の iPad を選択
→ ▶️ Run（Cmd + R）
→ iPad 上でアプリが起動！
```

初回起動時に iPad 側で：
- 「StopCam がカメラへのアクセスを求めています」→ **OK**
- 「StopCam が写真へのアクセスを求めています」→ **OK**

---

## 6. .ipa を SideStore 用にエクスポートする（配布時）

```
Xcode メニュー → Product > Archive
（少し時間がかかります）

Organizer ウィンドウが開いたら：
→ Distribute App
→ Custom
→ Direct Distribution（または Development）
→ Automatically manage signing（チェック済みのまま）
→ Export

→ 生成された StopCam.ipa を AirDrop か iCloud Drive で iPad に送る
→ iPad の SideStore で "+" → .ipa を選択 → インストール
```

---

## ファイル構成

```
StopCam/
├── App/
│   └── StopCamApp.swift          # エントリーポイント
├── Camera/
│   ├── CameraViewModel.swift     # カメラ制御・撮影ロジック
│   ├── CameraPreviewView.swift   # カメラライブプレビュー
│   └── OnionSkinOverlay.swift    # オニオンスキン表示
├── Frames/
│   ├── FrameStore.swift          # フレームデータ管理
│   └── FrameGridView.swift       # フレーム一覧グリッド
├── Photos/
│   └── PhotoLibraryManager.swift # 写真アプリ保存・アルバム管理
├── UI/
│   └── MainView.swift            # メイン画面
└── XCODE_SETUP.md                # この手順書
```
