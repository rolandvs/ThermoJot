import SwiftUI

struct ContentView: View {
    @StateObject private var printer = PrinterManager()

    @AppStorage("tekst") private var text = ""
    // Print settings start at the defaults every time the app launches.
    @State private var size = 0          // Normal
    @State private var align = 0         // Left
    @State private var bold = false
    @State private var asImage = false

    @State private var showPicker = false
    @State private var showAbout = false
    @FocusState private var editing: Bool

    private var connected: Bool { printer.connectedName != nil }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                printerBar

                TextEditor(text: $text)
                    .font(.system(size: size == 2 ? 26 : 15,
                                  weight: bold ? .bold : .regular,
                                  design: .monospaced))
                    .multilineTextAlignment(align == 1 ? .center : align == 2 ? .trailing : .leading)
                    .focused($editing)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Copy text in Notes and tap Paste…")
                                .foregroundStyle(.secondary)
                                .padding(16)
                                .allowsHitTesting(false)
                        }
                    }

                settings

                if let p = printer.progress {
                    ProgressView(value: p)
                }

                HStack(spacing: 10) {
                    PasteButton(payloadType: String.self) { items in
                        Task { @MainActor in
                            if let s = items.first { text = s }
                        }
                    }
                    .labelStyle(.titleAndIcon)

                    Button(role: .destructive) { text = "" } label: {
                        Label("Clear", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)

                    Button(action: printNow) {
                        Label("Print", systemImage: "printer.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .disabled(!connected || text.isEmpty || printer.progress != nil)
                }
                .controlSize(.large)
            }
            .padding()
            .navigationTitle(Text(verbatim: "ThermoJot"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showAbout = true } label: {
                        Image(systemName: "info.circle")
                    }
                    .accessibilityLabel(Text("About ThermoJot"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Feed paper") { printer.send(ESCPOS.feed) }
                        .disabled(!connected)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { editing = false }
                }
            }
            .sheet(isPresented: $showPicker) {
                PrinterPicker(printer: printer)
            }
            .sheet(isPresented: $showAbout) {
                AboutView()
            }
        }
    }

    private var printerBar: some View {
        HStack {
            Image(systemName: connected ? "printer.fill" : "printer")
                .foregroundStyle(connected ? .green : .secondary)
            Text(printer.status)
                .font(.subheadline)
                .lineLimit(2)
            Spacer()
            Button(connected ? LocalizedStringKey("Switch") : LocalizedStringKey("Connect")) { showPicker = true }
                .buttonStyle(.bordered)
        }
    }

    private var settings: some View {
        VStack(spacing: 10) {
            Picker("Size", selection: $size) {
                ForEach(TextSize.allCases, id: \.rawValue) { Text(verbatim: $0.label).tag($0.rawValue) }
            }
            .pickerStyle(.segmented)

            HStack {
                Picker("Alignment", selection: $align) {
                    ForEach(Align.allCases, id: \.rawValue) { Image(systemName: $0.symbol).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                Toggle("Bold", isOn: $bold)
                    .fixedSize()
            }

            Toggle("As image (emoji and all characters)", isOn: $asImage)
                .font(.subheadline)

            Label("Settings apply to the whole receipt and are only used when printing. The text box is an approximation; lines on the receipt wrap after \(TextSize(rawValue: size)?.columns ?? 32) characters.",
                  systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func printNow() {
        editing = false
        let o = PrintOptions(size: TextSize(rawValue: size) ?? .normal,
                             align: Align(rawValue: align) ?? .left,
                             bold: bold)
        printer.send(asImage ? ESCPOS.imageJob(text, o) : ESCPOS.textJob(text, o))
    }
}

struct PrinterPicker: View {
    @ObservedObject var printer: PrinterManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(printer.found) { f in
                        Button {
                            printer.connect(f.peripheral)
                            dismiss()
                        } label: {
                            HStack {
                                Text(f.name)
                                Spacer()
                                if f.name.uppercased().contains("58") {
                                    Image(systemName: "printer")
                                }
                            }
                        }
                    }
                } footer: {
                    Text(printer.isScanning
                         ? LocalizedStringKey("Searching… Receipt printers often have “58” in their name.")
                         : LocalizedStringKey("Not found? Turn the printer off and on again, then tap Search again."))
                }
            }
            .navigationTitle("Select Printer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if printer.isScanning {
                        ProgressView()
                    } else {
                        Button("Search Again") { printer.startScan() }
                    }
                }
            }
            .onAppear { printer.startScan() }
            .onDisappear { printer.stopScan() }
        }
    }
}

#Preview {
    ContentView()
}
