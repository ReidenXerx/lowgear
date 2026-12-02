import AppKit
import LowgearCore
import SwiftUI

struct MenuView: View {
    @EnvironmentObject var store: Store
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            section("On efficiency cores", empty: store.config.paused ? "Paused" : "Nothing right now") {
                ForEach(store.lowered) { row in
                    ProcessRow(row: row) {
                        Button { store.restore(row) } label: { Image(systemName: "hare") }
                            .help("Back on all cores (until it restarts)")
                    }
                }
            }
            section("Your busiest", empty: "Nothing busy") {
                ForEach(store.busiest) { row in
                    ProcessRow(row: row) {
                        Menu {
                            Button("Send to efficiency cores now") { store.lower(row) }
                            Button("Always send “\(row.name)”") { store.always(row) }
                        } label: { Image(systemName: "tortoise") }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                            .help("Move to the efficiency cores")
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                Text("Profiles").font(.caption).foregroundStyle(.secondary)
                ForEach($store.config.profiles) { $profile in
                    Toggle(isOn: $profile.enabled) {
                        HStack(spacing: 4) {
                            Text(profile.name)
                            if profile.onlyOnBattery { Image(systemName: "battery.50").foregroundStyle(.secondary).help("Only on battery") }
                            Text("\(profile.rules.filter(\.enabled).count)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch).controlSize(.mini)
                }
            }
            Divider()
            HStack {
                Button("Rules…") { openWindow(id: "rules"); NSApp.activate(ignoringOtherApps: true) }
                Spacer()
                Toggle("Open at login", isOn: Binding(get: { store.launchAtLogin }, set: { store.setLaunchAtLogin($0) }))
                    .toggleStyle(.checkbox).controlSize(.small)
                Button("Quit") { NSApp.terminate(nil) }
            }
            .controlSize(.small)
        }
        .padding(12)
        .frame(width: 360)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Lowgear").font(.headline)
                Text("\(store.lowered.count) on \(store.cores.efficiency) efficiency cores · \(store.cores.performance) performance cores free\(store.onBattery ? " · on battery" : "")")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Pause", isOn: $store.config.paused).toggleStyle(.switch).controlSize(.mini)
                .help("Put everything back on all cores and stop matching")
        }
    }

    @ViewBuilder
    private func section<Content: View>(_ title: String, empty: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            let rows = title.hasPrefix("On") ? store.lowered : store.busiest
            if rows.isEmpty { Text(empty).font(.callout).foregroundStyle(.tertiary) }
            else { content() }
        }
    }
}

struct ProcessRow<Action: View>: View {
    let row: Row
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(row.name).font(.callout.weight(.medium)).lineLimit(1)
                    if let reason = row.reason { Text(reason).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                }
                Text(row.command).font(.caption2.monospaced()).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                    .help(row.command)
            }
            Spacer(minLength: 4)
            Text(String(format: "%.0f%%", row.cpu)).font(.caption.monospacedDigit()).foregroundStyle(row.cpu > 50 ? .orange : .secondary)
                .frame(width: 38, alignment: .trailing)
            action().buttonStyle(.borderless).frame(width: 22)
        }
    }
}
