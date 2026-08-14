import CoreBluetooth
import Foundation

struct DiscoveredDevice: Identifiable {
    let id: UUID
    let peripheral: CBPeripheral?
    var name: String
    var rssi: Int

    /// 正式掃描結果使用此初始化方法。
    init(peripheral: CBPeripheral, name: String, rssi: Int) {
        self.id = peripheral.identifier
        self.peripheral = peripheral
        self.name = name
        self.rssi = rssi
    }

    /// 僅供 SwiftUI Preview 使用，不建立實際 CBPeripheral。
    init(previewName: String, rssi: Int, id: UUID = UUID()) {
        self.id = id
        self.peripheral = nil
        self.name = previewName
        self.rssi = rssi
    }
}

@MainActor
final class BLEManager: NSObject, ObservableObject {
    enum State: Equatable {
        case bluetoothOff, idle, scanning, connecting, ready, sending, failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var devices: [DiscoveredDevice] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var progress = 0.0

    private static let serviceUUID = CBUUID(string: "FFE0")
    private static let characteristicUUID = CBUUID(string: "FFE1")
    private var central: CBCentralManager?
    private var connectedPeripheral: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var stateBeforeScan: State?

    override convenience init() {
        self.init(previewState: nil)
    }

    /// previewState 非 nil 時不啟動 CoreBluetooth，避免 Xcode Preview 嘗試存取藍牙。
    init(previewState: State?) {
        super.init()
        if let previewState {
            state = previewState
        } else {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    /// 送出字幕按鈕的單一來源：
    /// 只要目前連線與可寫 characteristic 存在，且不是切換連線中的 connecting／藍牙關閉，
    /// 即視為可送出。避免掃描/取消流程造成 UI 與連線實際狀態不同步。
    var isReadyToSend: Bool {
        connectedPeripheral != nil
            && writeCharacteristic != nil
            && state != .connecting
            && state != .bluetoothOff
    }

    var statusText: String {
        switch state {
        case .bluetoothOff: return "請開啟 iPhone 藍牙"
        case .idle: return "尚未連接字幕機"
        case .scanning: return "正在搜尋 HM-10…"
        case .connecting: return "正在連線…"
        case .ready: return "已連線：\(connectedName ?? "HM-10")"
        case .sending: return "正在傳送字幕…"
        case .failed(let message): return message
        }
    }

    func startScan() {
        // Preview 模式沒有 central，直接保留預覽狀態與假資料。
        guard let central else { return }
        guard central.state == .poweredOn else { state = .bluetoothOff; return }
        devices.removeAll()
        if state != .scanning { stateBeforeScan = state }
        state = .scanning
        central.scanForPeripherals(withServices: [Self.serviceUUID], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        central?.stopScan()
        if state == .scanning {
            if connectedPeripheral != nil && writeCharacteristic != nil {
                state = .ready
            } else {
                state = stateBeforeScan ?? .idle
            }
        }
        stateBeforeScan = nil
    }

    func connect(_ item: DiscoveredDevice) {
        stopScan()
        state = .connecting
        guard let peripheral = item.peripheral else { return }
        central?.connect(peripheral)
    }

    func disconnect() {
        if let connectedPeripheral { central?.cancelPeripheralConnection(connectedPeripheral) }
        resetConnection()
        state = .idle
    }

    func send(text: String) {
        guard isReadyToSend, let peripheral = connectedPeripheral, let characteristic = writeCharacteristic else {
            state = .failed("請先連接字幕機")
            return
        }

        do {
            // 前後各加一個空白，避免 Arduino 吃頭尾字；UI 顯示保持原字串不受影響。
            let paddedText = " \(text) "
            let glyphs = GlyphRenderer.render(text: paddedText)
            let packets = try LEDProtocol.packets(for: glyphs)
            transmit(packets: packets, peripheral: peripheral, characteristic: characteristic)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// 傳送 6 格螢幕測試圖案：
    /// 向左實心箭頭、實心方塊、實心圓、實心三角形、空白、空白。
    /// 圖案可檢查方向、上下位置、模組邊界與清除後是否仍有殘影。
    func sendScreenTest() {
        guard isReadyToSend, let peripheral = connectedPeripheral, let characteristic = writeCharacteristic else {
            state = .failed("請先連接字幕機")
            return
        }

        do {
            let glyphs = ScreenTestPatterns.all
            let packets = try LEDProtocol.packets(for: glyphs)
            transmit(packets: packets, peripheral: peripheral, characteristic: characteristic)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// 共用傳輸流程：字幕與全亮測試均採相同 SetMsg／AddMsg 協定。
    private func transmit(
        packets: [Data],
        peripheral: CBPeripheral,
        characteristic: CBCharacteristic
    ) {
        state = .sending
        progress = 0

        Task { @MainActor in
            // 依實際 ATT 寫入上限切片；Arduino 會跨片累積並依長度解析。
            let withResponse = characteristic.properties.contains(.write)
            let writeType: CBCharacteristicWriteType = withResponse ? .withResponse : .withoutResponse
            let maximum = max(20, peripheral.maximumWriteValueLength(for: writeType))
            var sentPackets = 0

            for packet in packets {
                for start in stride(from: 0, to: packet.count, by: maximum) {
                    let end = min(start + maximum, packet.count)
                    peripheral.writeValue(packet.subdata(in: start..<end), for: characteristic, type: writeType)
                    // HM-10 UART 與 Arduino 解析需要節流，避免連續資料遺失。
                    try? await Task.sleep(nanoseconds: withResponse ? 45_000_000 : 65_000_000)
                }
                sentPackets += 1
                progress = Double(sentPackets) / Double(packets.count)
                try? await Task.sleep(nanoseconds: 60_000_000)
            }
            state = .ready
        }
    }

    private func resetConnection() {
        connectedPeripheral = nil
        writeCharacteristic = nil
        connectedName = nil
        progress = 0
    }
}

/// 產生 Arduino 使用的 16×16、每列高位元組在前的測試點陣。
private enum ScreenTestPatterns {
    static let all: [[UInt8]] = [
        leftArrow,
        filledSquare,
        filledCircle,
        filledTriangle,
        blank,
        blank
    ]

    /// 將 16 列 UInt16 轉成 32 bytes；bit 15 是最左側像素。
    private static func bytes(_ rows: [UInt16]) -> [UInt8] {
        precondition(rows.count == 16)
        return rows.flatMap { row in
            [UInt8((row >> 8) & 0xFF), UInt8(row & 0xFF)]
        }
    }

    /// 實心向左箭頭，箭頭尖端朝左，可確認水平顯示方向。
    static let leftArrow = bytes([
        0b0000000000000000,
        0b0000001000000000,
        0b0000011000000000,
        0b0000111000000000,
        0b0001111000000000,
        0b0011111111111000,
        0b0111111111111000,
        0b1111111111111000,
        0b1111111111111000,
        0b0111111111111000,
        0b0011111111111000,
        0b0001111000000000,
        0b0000111000000000,
        0b0000011000000000,
        0b0000001000000000,
        0b0000000000000000
    ])

    /// 四周保留 2 pixels，方便確認 16×16 格子的上下左右邊界。
    static let filledSquare = bytes([
        0x0000, 0x0000,
        0x3FFC, 0x3FFC, 0x3FFC, 0x3FFC,
        0x3FFC, 0x3FFC, 0x3FFC, 0x3FFC,
        0x3FFC, 0x3FFC, 0x3FFC, 0x3FFC,
        0x0000, 0x0000
    ])

    /// 近似 14×14 實心圓，可觀察列／行映射是否造成變形。
    static let filledCircle = bytes([
        0x0000,
        0x07E0,
        0x1FF8,
        0x3FFC,
        0x7FFE,
        0x7FFE,
        0xFFFF,
        0xFFFF,
        0xFFFF,
        0xFFFF,
        0x7FFE,
        0x7FFE,
        0x3FFC,
        0x1FF8,
        0x07E0,
        0x0000
    ])

    /// 尖端朝上、底邊在下的實心三角形，可確認垂直方向。
    static let filledTriangle = bytes([
        0x0000,
        0x0180,
        0x0180,
        0x03C0,
        0x03C0,
        0x07E0,
        0x07E0,
        0x0FF0,
        0x0FF0,
        0x1FF8,
        0x1FF8,
        0x3FFC,
        0x3FFC,
        0x7FFE,
        0xFFFF,
        0x0000
    ])

    static let blank = [UInt8](repeating: 0x00, count: LEDProtocol.glyphByteCount)
}

extension BLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            if central.state != .poweredOn {
                resetConnection()
                state = .bluetoothOff
            } else if state == .bluetoothOff {
                state = .idle
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        Task { @MainActor in
            let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? "未命名 HM-10"
            let item = DiscoveredDevice(peripheral: peripheral, name: name, rssi: RSSI.intValue)
            if let index = devices.firstIndex(where: { $0.id == item.id }) { devices[index] = item } else { devices.append(item) }
            devices.sort { $0.rssi > $1.rssi }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            connectedPeripheral = peripheral
            connectedName = peripheral.name ?? "HM-10"
            peripheral.delegate = self
            peripheral.discoverServices([Self.serviceUUID])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in state = .failed(error?.localizedDescription ?? "無法連接字幕機") }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        Task { @MainActor in
            resetConnection()
            state = error == nil ? .idle : .failed(error!.localizedDescription)
        }
    }
}

#if DEBUG
extension BLEManager {
    /// 建立不會啟動 CoreBluetooth 的 Preview 資料。
    static func preview(
        state: State,
        connectedName: String? = nil,
        progress: Double = 0,
        devices: [DiscoveredDevice] = []
    ) -> BLEManager {
        let manager = BLEManager(previewState: state)
        manager.connectedName = connectedName
        manager.progress = progress
        manager.devices = devices
        return manager
    }
}
#endif

extension BLEManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        Task { @MainActor in
            guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID }) else {
                state = .failed("找不到 FFE0 Service")
                return
            }
            peripheral.discoverCharacteristics([Self.characteristicUUID], for: service)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        Task { @MainActor in
            guard error == nil, let characteristic = service.characteristics?.first(where: { $0.uuid == Self.characteristicUUID }) else {
                state = .failed("找不到 FFE1 Characteristic")
                return
            }
            writeCharacteristic = characteristic
            if characteristic.properties.contains(.notify) { peripheral.setNotifyValue(true, for: characteristic) }
            state = .ready
        }
    }
}
