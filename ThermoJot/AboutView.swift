import SwiftUI

/// Who made the app. Change these in one place.
enum AppInfo {
    static let author = "Roland van Straten"
    static let company = "MatchMakers"
    static let email = "info@match-makers.eu"
}

/// The About sheet, opened with the ⓘ button on the main screen.
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    /// "1.0 (1)" — read from the app bundle, so it never goes out of date.
    private var version: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    /// "© 2026 MatchMakers" — from NSHumanReadableCopyright in the Info.plist.
    private var copyright: String {
        Bundle.main.infoDictionary?["NSHumanReadableCopyright"] as? String
            ?? "© \(AppInfo.company)"
    }

    /// mailto: link with the version in the subject, so feedback says which build it is about.
    private var mailURL: URL? {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = AppInfo.email
        c.queryItems = [URLQueryItem(name: "subject", value: "ThermoJot \(version)")]
        return c.url
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image("AboutIcon")
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 110, height: 110)
                        .clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
                        .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                        .accessibilityHidden(true)
                        .padding(.top, 24)

                    VStack(spacing: 6) {
                        Text(verbatim: "ThermoJot")
                            .font(.largeTitle.bold())
                        Text("Quick notes to your ticket printer")
                            .foregroundStyle(.secondary)
                        Text("Version \(version)")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }
                    .multilineTextAlignment(.center)

                    VStack(alignment: .leading, spacing: 14) {
                        Label("No data collected. Your text stays on your iPhone and is only sent to your printer over Bluetooth.",
                              systemImage: "lock.shield")
                        Label("Works with 58 mm ESC/POS Bluetooth receipt printers.",
                              systemImage: "printer")
                    }
                    .font(.subheadline)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    VStack(spacing: 6) {
                        Text("Made by \(AppInfo.author)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if let mailURL {
                            Link(destination: mailURL) {
                                Label { Text(verbatim: AppInfo.email) } icon: { Image(systemName: "envelope") }
                            }
                            .font(.footnote)
                        }
                        Text(verbatim: copyright)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                        Text("ESC/POS is a trademark of Seiko Epson Corporation.")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .multilineTextAlignment(.center)
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    AboutView()
}
