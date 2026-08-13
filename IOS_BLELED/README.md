# BLE LED 字幕機 iOS 現代化版

這是舊 `bt_test2.0` 的 SwiftUI 重寫版，支援 iOS 16 以上與目前 Xcode。

## 已修正

- 移除 Storyboard 固定座標，改用 SwiftUI 響應式排版與安全區域。
- 移除已過時的 MBProgressHUD。
- 掃描頁改用 SwiftUI Sheet，修正深色背景與導覽列文字不可見。
- 鍵盤不再遮住主要按鈕，提供「完成」按鈕與滑動收合。
- 新增 16×16 LED 字型預覽。
- 大型點陣預覽可用「上一字／▶ 下一字」逐字切換。
- 預覽區下方會排列全部字幕的小型點陣，點選縮圖即可直接跳到該字。
- 「螢幕測試」依序送出 6 格：向左實心箭頭、實心方塊、實心圓、實心三角形及 2 格空白，用於檢查方向、模組排列、形狀失真與殘影。
- 主畫面依使用者最新版配置：送出按鈕移至連線卡片；未連線時以單一無線電波圖示開啟字幕機掃描，不再使用放大鏡。
- 補齊 SwiftUI Preview：未連線、已連線、傳送中、錯誤、掃描中、掃描結果及獨立 LED 點陣。
- Preview 模式不會啟動 CoreBluetooth，不會跳出藍牙權限或改變預覽狀態。
- 共享 Run Scheme 已預設加入 `IDEPreferLogStreaming=YES`，修正部分 Xcode／實體 iPhone 的 logging system 初始化訊息。
- CoreBluetooth 使用 FFE0 Service、FFE1 Characteristic。
- 保留 `SetMsg=`／`AddMsg=`＋2-byte 大端序長度＋32-byte 點陣協定。
- 依 BLE 最大寫入長度切片並節流，提升 HM-10 傳輸穩定度。

## 使用方式

1. 用 Xcode 開啟 `BLELEDModernIOS.xcodeproj`。
2. 在 Target → Signing & Capabilities 選擇您的 Team。
3. 修改 Bundle Identifier（若 Xcode 顯示與他人重複）。
4. 使用實體 iPhone 執行；模擬器無法連接附近的 HM-10。
5. 按「選擇字幕機」，連線後輸入字幕並按「送出字幕」。

## Arduino 相容性

本 App 送出的每個字仍是：

```text
SetMsg= 00 22 [32-byte 點陣]
AddMsg= 00 22 [32-byte 點陣]
```

因此可配合原 GitHub Arduino Fix 版。若 HM-10 接 Mega 的 D0/D1，Arduino 使用 `Serial.begin(9600)`；若改接 D18/D19，Arduino 必須改用 `Serial1` 並自行讀取 Serial1。

## 參考

- https://github.com/nokia6102/BLE_LED2
- https://developer.apple.com/documentation/corebluetooth
- https://developer.apple.com/xcode/swiftui/
