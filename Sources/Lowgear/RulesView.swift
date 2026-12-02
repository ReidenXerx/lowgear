import LowgearCore
import SwiftUI

struct RulesView: View {
    @EnvironmentObject var store: Store
    @State private var selection: UUID?

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach($store.config.profiles) { $profile in
                    HStack {
                        Toggle("", isOn: $profile.enabled).labelsHidden().toggleStyle(.checkbox)
                        Text(profile.name.isEmpty ? "Untitled" : profile.name)
                        Spacer()
                        Text("\(profile.rules.count)").foregroundStyle(.secondary)
                    }
                    .tag(profile.id)
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button { addProfile() } label: { Image(systemName: "plus") }.help("New profile")
                    Button { removeProfile() } label: { Image(systemName: "minus") }.disabled(selection == nil).help("Delete profile")
                    Spacer()
                    Menu("…") { Button("Restore starter profiles") { store.config = .defaults; selection = nil } }
                        .menuStyle(.borderlessButton).fixedSize()
                }
                .buttonStyle(.borderless).padding(8)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200)
        } detail: {
            if let i = store.config.profiles.firstIndex(where: { $0.id == selection }) {
                ProfileEditor(profile: $store.config.profiles[i])
            } else {
                Text("Choose a profile").foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 720, minHeight: 440)
        .onAppear { if selection == nil { selection = store.config.profiles.first?.id } }
    }

    private func addProfile() {
        let p = Profile(name: "New profile", rules: [])
        store.config.profiles.append(p); selection = p.id
    }

    private func removeProfile() {
        store.config.profiles.removeAll { $0.id == selection }
        selection = store.config.profiles.first?.id
    }
}

struct ProfileEditor: View {
    @EnvironmentObject var store: Store
    @Binding var profile: Profile

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $profile.name)
                Toggle("On", isOn: $profile.enabled)
                Toggle("Only on battery", isOn: $profile.onlyOnBattery)
            }
            Section {
                ForEach($profile.rules) { $rule in RuleEditor(rule: $rule) { profile.rules.removeAll { $0.id == rule.id } } }
                Button { profile.rules.append(Rule(name: "New rule", pattern: "")) } label: { Label("Add rule", systemImage: "plus") }
            } header: {
                Text("Rules: a process goes to the efficiency cores when any rule matches it")
            } footer: {
                Text("Patterns are regular expressions, case-insensitive, searched anywhere in the chosen field. Only your own processes can be moved; quitting Lowgear puts everything back.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

struct RuleEditor: View {
    @EnvironmentObject var store: Store
    @Binding var rule: Rule
    let onDelete: () -> Void

    var body: some View {
        let preview = Matcher.preview(rule, in: store.processes)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Toggle("", isOn: $rule.enabled).labelsHidden()
                TextField("", text: $rule.name, prompt: Text("Rule name")).labelsHidden().textFieldStyle(.plain)
                    .font(.body.weight(.medium)).multilineTextAlignment(.leading)
                Spacer()
                Picker("", selection: $rule.field) {
                    Text("Command line").tag(MatchField.command)
                    Text("Name").tag(MatchField.name)
                    Text("Path").tag(MatchField.path)
                }
                .labelsHidden().fixedSize()
                Toggle("Children too", isOn: $rule.includeChildren).toggleStyle(.checkbox)
                Button(role: .destructive, action: onDelete) { Image(systemName: "trash") }.buttonStyle(.borderless)
            }
            TextField("", text: $rule.pattern, prompt: Text("Regular expression, e.g. craco\\s+start"))
                .labelsHidden().font(.callout.monospaced()).textFieldStyle(.roundedBorder).multilineTextAlignment(.leading)
            Group {
                if rule.pattern.isEmpty { Text("Empty pattern: matches nothing") }
                else if let preview {
                    Text(preview.isEmpty ? "Matches nothing running now" : "Matches now: " + preview.prefix(6).map { "\($0.name) (\($0.pid))" }.joined(separator: ", ") + (preview.count > 6 ? " +\(preview.count - 6)" : ""))
                } else { Text("Not a valid regular expression").foregroundStyle(.red) }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
