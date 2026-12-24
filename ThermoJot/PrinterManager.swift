import Combine
import CoreBluetooth
import Foundation

/// Een gevonden Bluetooth-apparaat in de lijst.
struct FoundPrinter: Identifiable {
    let id: UUID
    let name: String
    let peripheral: CBPeripheral
}

/// Zoekt, verbindt en stuurt bytes naar een ESC/POS-bonprinter via Bluetooth LE.
@MainActor
final class PrinterManager: NSObject, ObservableObject {
    @Published var status = String(localized: "Not connected")
    @Published var found: [FoundPrinter] = []
    @Published var connectedName: String?
    @Published var isScanning = false
    @Published var progress: Double?

    private var central: CBCentralManager!
    private var printer: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var queue: [Data] = []
    private var total = 0

    private let savedKey = "laatstePrinter"
    /// Bekende servicenummers van goedkope 58 mm-printers; deze krijgen voorrang.
    private let preferred: [CBUUID] = [
        "18F0",
        "E7810A71-73AE-499D-8C15-FAA9AEF0C3F2",
        "49535343-FE7D-4AE5-8FA9-9FAFD205E455",
        "FF00", "FFE0", "FFF0",
    ].map { CBUUID(string: $0) }

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: Zoeken en verbinden

    func startScan() {
        guard central.state == .poweredOn else {
            status = String(localized: "Bluetooth is off or access was denied")
            return
        }
        found = []
        isScanning = true
        central.scanForPeripherals(withServices: nil, options: nil)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 15_000_000_000)
            self?.stopScan()
        }
    }

    func stopScan() {
        guard isScanning else { return }
        central.stopScan()
        isScanning = false
    }

    func connect(_ p: CBPeripheral) {
        stopScan()
        if let old = printer, old.identifier != p.identifier {
            central.cancelPeripheralConnection(old)
        }
        printer = p
        writeChar = nil
        connectedName = nil
        p.delegate = self
        status = String(localized: "Connecting to \(p.name ?? String(localized: "printer"))…")
        central.connect(p, options: nil)
    }

    // MARK: Versturen

    func send(_ data: Data) {
        guard let p = printer, let c = writeChar, p.state == .connected else {
            status = String(localized: "Not connected")
            return
        }
        let noResp = c.properties.contains(.writeWithoutResponse)
        let maxLen = p.maximumWriteValueLength(for: noResp ? .withoutResponse : .withResponse)
        let size = max(20, min(maxLen, 128))
        queue = stride(from: 0, to: data.count, by: size).map {
            data.subdata(in: $0..<min($0 + size, data.count))
        }
        total = max(queue.count, 1)
        progress = 0
        status = String(localized: "Printing…")
        sendNext()
    }

    private func sendNext() {
        guard let p = printer, let c = writeChar else { return }
        guard !queue.isEmpty else {
            if progress != nil {
                progress = nil
                status = String(localized: "Done – connected to \(connectedName ?? String(localized: "printer"))")
            }
            return
        }
        if c.properties.contains(.writeWithoutResponse) {
            // Wacht op peripheralIsReady als de buffer van iOS vol is.
            guard p.canSendWriteWithoutResponse else { return }
            p.writeValue(queue.removeFirst(), for: c, type: .withoutResponse)
            progress = 1 - Double(queue.count) / Double(total)
            // Kleine pauze zodat de printerbuffer niet overloopt.
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 8_000_000)
                self?.sendNext()
            }
        } else {
            p.writeValue(queue.removeFirst(), for: c, type: .withResponse)
            progress = 1 - Double(queue.count) / Double(total)
            // Volgende stuk gaat in didWriteValueFor.
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension PrinterManager: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            status = String(localized: "Not connected")
            // Automatisch opnieuw verbinden met de vorige printer.
            if let s = UserDefaults.standard.string(forKey: savedKey),
               let id = UUID(uuidString: s),
               let p = central.retrievePeripherals(withIdentifiers: [id]).first {
                connect(p)
            }
        case .unauthorized:
            status = String(localized: "Allow Bluetooth access in Settings")
        case .poweredOff:
            status = String(localized: "Turn on Bluetooth")
        default:
            status = String(localized: "Bluetooth unavailable")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        guard let name, !name.isEmpty else { return }
        if !found.contains(where: { $0.id == peripheral.identifier }) {
            found.append(FoundPrinter(id: peripheral.identifier, name: name, peripheral: peripheral))
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        status = String(localized: "Printer found, setting up…")
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        status = String(localized: "Connection failed: \(error?.localizedDescription ?? String(localized: "unknown error"))")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral.identifier == printer?.identifier else { return }
        writeChar = nil
        connectedName = nil
        queue = []
        progress = nil
        status = String(localized: "Connection lost")
    }
}

// MARK: - CBPeripheralDelegate

extension PrinterManager: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for s in peripheral.services ?? [] {
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] {
            let canWrite = c.properties.contains(.write) || c.properties.contains(.writeWithoutResponse)
            guard canWrite else { continue }
            let currentIsPreferred = writeChar.flatMap { $0.service }.map { preferred.contains($0.uuid) } ?? false
            if writeChar == nil || (preferred.contains(service.uuid) && !currentIsPreferred) {
                writeChar = c
            }
        }
        if writeChar != nil {
            let name = peripheral.name ?? String(localized: "printer")
            connectedName = name
            status = String(localized: "Connected to \(name)")
            UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: savedKey)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            queue = []
            progress = nil
            status = String(localized: "Printing failed: \(error.localizedDescription)")
            return
        }
        sendNext()
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        sendNext()
    }
}
