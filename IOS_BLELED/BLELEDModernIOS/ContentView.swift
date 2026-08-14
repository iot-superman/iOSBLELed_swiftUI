import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var bluetooth: BLEManager
    @State private var text = "桃園發大財"
    @State private var previewIndex = 0
    @State private var showingScanner = false
    @FocusState private var inputFocused: Bool

    private var characters: [Character] { Array(text.prefix(LEDProtocol.maximumCharacters)) }
    private var safePreviewIndex: Int {
        guard !characters.isEmpty else { return 0 }
        return min(max(previewIndex, 0), characters.count - 1)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    connectionCard
                    glyphPreview
                    textEditor
                    actionButtons
                    protocolCard
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("藍牙字幕控制中心")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { inputFocused = false }
                }
            }
            .sheet(isPresented: $showingScanner) {
                ScannerView(isPresented: $showingScanner)
                    .environmentObject(bluetooth)
            }
        }
    }

    private var connectionCard: some View {
        HStack(spacing: 12) {
            Image(systemName: bluetooth.isReadyToSend ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                .font(.title2)
                .foregroundStyle(bluetooth.isReadyToSend ? .green : .orange)
            VStack(alignment: .leading, spacing: 3) {
                Text("HM-10 字幕機").font(.headline)
                Text(bluetooth.statusText).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()

            // 依使用者新版配置：送出按鈕放在連線卡片內。
            Button {
                inputFocused = false
                bluetooth.send(text: text)
            } label: {
                Image(systemName: bluetooth.state == .sending ? "ellipsis.circle.fill" : "paperplane.fill")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!bluetooth.isReadyToSend || characters.isEmpty)
            .accessibilityLabel(bluetooth.state == .sending ? "字幕傳送中" : "送出字幕")

            if bluetooth.isReadyToSend {
                Button("中斷", role: .destructive) { bluetooth.disconnect() }.buttonStyle(.bordered)
            } else {
                Button {
                    inputFocused = false
                    showingScanner = true
                } label: {
                    // 單一無線裝置圖示，比放大鏡更能聯想到搜尋字幕機。
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityLabel("選擇字幕機")
            }
        }
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private var glyphPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("16×16 LED 預覽").font(.headline)
                Spacer()
                if !characters.isEmpty {
                    Text("第 \(safePreviewIndex + 1)／\(characters.count) 字")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if !characters.isEmpty {
                HStack(spacing: 12) {
                    Button {
                        previewIndex = max(0, safePreviewIndex - 1)
                    } label: {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.system(size: 36))
                    }
                    .disabled(safePreviewIndex == 0)
                    .accessibilityLabel("上一個字")

                    GlyphGrid(bytes: GlyphRenderer.render(character: characters[safePreviewIndex]))
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 280)

                    Button {
                        previewIndex = min(characters.count - 1, safePreviewIndex + 1)
                    } label: {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 38))
                    }
                    .disabled(safePreviewIndex >= characters.count - 1)
                    .accessibilityLabel("下一個字")
                }
                .frame(maxWidth: .infinity)

                Text("目前預覽「\(String(characters[safePreviewIndex]))」；送出時會傳送全部 \(characters.count) 字")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                // 一行顯示所有字的縮圖；超過螢幕寬度時可左右滑動。
                ScrollView(.horizontal, showsIndicators: true) {
                    HStack(spacing: 8) {
                        ForEach(Array(characters.enumerated()), id: \.offset) { index, character in
                            Button {
                                previewIndex = index
                            } label: {
                                VStack(spacing: 4) {
                                    GlyphGrid(bytes: GlyphRenderer.render(character: character))
                                        .frame(width: 52, height: 52)
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 7)
                                                .stroke(
                                                    index == safePreviewIndex ? Color.accentColor : Color.clear,
                                                    lineWidth: 3
                                                )
                                        }
                                    Text(String(character))
                                        .font(.caption2)
                                        .foregroundStyle(index == safePreviewIndex ? Color.accentColor : Color.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("預覽第 \(index + 1) 字，\(String(character))")
                        }
                    }
                    .padding(.vertical, 3)
                }
            } else {
                EmptyStateView(title: "尚無字幕", systemImage: "text.cursor", message: "請在下方輸入文字")
                    .frame(height: 220)
            }
        }
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private var textEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("字幕內容").font(.headline)
                Spacer()
                Text("\(characters.count) / \(LEDProtocol.maximumCharacters)").font(.caption).foregroundStyle(.secondary)
            }
            TextEditor(text: Binding(
                get: { text },
                set: { newValue in
                    text = String(newValue.prefix(LEDProtocol.maximumCharacters))
                    let newCount = text.count
                    if newCount == 0 {
                        previewIndex = 0
                    } else if previewIndex >= newCount {
                        previewIndex = newCount - 1
                    }
                }
            ))
            .focused($inputFocused)
            .font(.title3)
            .frame(minHeight: 100)
            .padding(8)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }

    private var actionButtons: some View {
        VStack(spacing: 12) {
            Button {
                inputFocused = false
                showingScanner = true
            } label: {
                Label(bluetooth.isReadyToSend ? "更換字幕機" : "選擇字幕機", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            Button {
                inputFocused = false
                bluetooth.send(text: text)
            } label: {
                Label(bluetooth.state == .sending ? "傳送中…" : "送出字幕", systemImage: "paperplane.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!bluetooth.isReadyToSend || characters.isEmpty)
            
            Button {
                inputFocused = false
                bluetooth.sendScreenTest()
            } label: {
                Label("螢幕測試", systemImage: "testtube.2")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.orange)
            .controlSize(.large)
            .disabled(!bluetooth.isReadyToSend)

            if bluetooth.state == .sending { ProgressView(value: bluetooth.progress) }
        }
    }

    private var protocolCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("相容協定").font(.headline)
            Text("HM-10：FFE0 / FFE1")
            Text("Arduino：SetMsg= / AddMsg=，每字 32 bytes")
            Text("螢幕測試：左箭頭、方塊、圓形、三角形、2 格空白")
        }
        .font(.footnote).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct GlyphGrid: View {
    let bytes: [UInt8]

    var body: some View {
        Canvas { context, size in
            let cell = min(size.width, size.height) / 16
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            for y in 0..<16 {
                let row = UInt16(bytes[y * 2]) << 8 | UInt16(bytes[y * 2 + 1])
                for x in 0..<16 where row & UInt16(1 << (15 - x)) != 0 {
                    let rect = CGRect(x: CGFloat(x) * cell + 1, y: CGFloat(y) * cell + 1, width: cell - 2, height: cell - 2)
                    context.fill(Path(ellipseIn: rect), with: .color(.red))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityLabel("LED 字型預覽")
    }
}

struct ScannerView: View {
    @EnvironmentObject private var bluetooth: BLEManager
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            Group {
                if bluetooth.devices.isEmpty {
                    EmptyStateView(
                        title: bluetooth.state == .scanning ? "正在搜尋字幕機" : "尚未找到字幕機",
                        systemImage: "antenna.radiowaves.left.and.right",
                        message: "請確認 HM-10 已通電且位於附近"
                    )
                } else {
                    List(bluetooth.devices) { device in
                        Button {
                            bluetooth.connect(device)
                        } label: {
                            HStack {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                VStack(alignment: .leading) {
                                    Text(device.name).foregroundStyle(.primary)
                                    Text(device.id.uuidString).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text("\(device.rssi) dBm").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("選擇字幕機")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { bluetooth.stopScan(); isPresented = false } }
                ToolbarItem(placement: .primaryAction) { Button("重新搜尋") { bluetooth.startScan() } }
            }
            .onAppear { bluetooth.startScan() }
            .onDisappear { bluetooth.stopScan() }
            .onChange(of: bluetooth.isReadyToSend) { ready in if ready { isPresented = false } }
        }
        .presentationDetents([.medium, .large])
    }
}

struct EmptyStateView: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage).font(.system(size: 42)).foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            ContentView()
                .environmentObject(BLEManager.preview(state: .idle))
                .previewDisplayName("主畫面－尚未連線")

            ContentView()
                .environmentObject(BLEManager.preview(state: .bluetoothOff))
                .previewDisplayName("主畫面－藍牙未開啟")

            ContentView()
                .environmentObject(BLEManager.preview(state: .connecting, connectedName: "XM-10"))
                .previewDisplayName("主畫面－正在連線")

            ContentView()
                .environmentObject(BLEManager.preview(state: .ready, connectedName: "XM-10"))
                .previewDisplayName("主畫面－XM-10 已連線")

            ContentView()
                .environmentObject(BLEManager.preview(state: .sending, connectedName: "XM-10", progress: 0.6))
                .previewDisplayName("主畫面－傳送中 60%")

            ContentView()
                .environmentObject(BLEManager.preview(state: .failed("找不到 FFE1 Characteristic")))
                .previewDisplayName("主畫面－連線錯誤")
        }
    }
}

struct ScannerView_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            ScannerView(isPresented: .constant(true))
                .environmentObject(BLEManager.preview(state: .scanning))
                .previewDisplayName("掃描頁－搜尋中")

            ScannerView(isPresented: .constant(true))
                .environmentObject(BLEManager.preview(
                    state: .scanning,
                    devices: [
                        DiscoveredDevice(previewName: "XM-10", rssi: -48, id: UUID(uuidString: "20914830-E1FE-4A22-9000-000000000001")!),
                        DiscoveredDevice(previewName: "HMSoft", rssi: -67, id: UUID(uuidString: "20914830-E1FE-4A22-9000-000000000002")!),
                        DiscoveredDevice(previewName: "BT05", rssi: -82, id: UUID(uuidString: "20914830-E1FE-4A22-9000-000000000003")!)
                    ]
                ))
                .previewDisplayName("掃描頁－找到裝置")
        }
    }
}

struct GlyphGrid_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 20) {
            GlyphGrid(bytes: GlyphRenderer.render(character: "桃"))
            Text("16×16 點陣：桃")
        }
        .padding()
        .previewLayout(.fixed(width: 360, height: 420))
        .previewDisplayName("LED 點陣預覽")
    }
}

struct GlyphNavigation_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environmentObject(BLEManager.preview(state: .ready, connectedName: "XM-10"))
            .previewDisplayName("逐字切換＋全部縮圖列")
    }
}

struct ScreenTestButton_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environmentObject(BLEManager.preview(state: .ready, connectedName: "XM-10"))
            .previewDisplayName("螢幕測試按鈕")
    }
}
