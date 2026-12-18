//
//  SettingsView.swift
//  Tilde
//

import SwiftUI
#if canImport(KeyboardShortcuts)
import KeyboardShortcuts
#endif

/// Tilde's entire settings, on one screen (PRODUCT.md §22).
struct SettingsView: View {
    @AppStorage(AppSettings.appearanceKey) private var appearance = AppearanceSetting.system
    @AppStorage(AppSettings.fontSizeKey) private var fontSize = AppSettings.defaultFontSize
    @AppStorage(AppSettings.wordWrapKey) private var wordWrap = AppSettings.defaultWordWrap
    @AppStorage(AppSettings.lineNumbersKey) private var lineNumbers = AppSettings.defaultLineNumbers
    @AppStorage(AppSettings.markdownStylingKey) private var markdownStyling = AppSettings.defaultMarkdownStyling
    #if canImport(Sparkle)
    @ObservedObject var updater: Updater
    private let height: CGFloat = 590
    #else
    private let height: CGFloat = 490
    #endif

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppearanceSetting.allCases) { setting in
                        Text(setting.label).tag(setting)
                    }
                }
                .pickerStyle(.radioGroup)
            }

            Section("Editor") {
                Stepper(
                    "Font Size: \(Int(fontSize)) pt",
                    value: $fontSize,
                    in: AppSettings.fontSizeRange,
                    step: 1
                )
                Toggle("Word Wrap", isOn: $wordWrap)
                Toggle("Line Numbers", isOn: $lineNumbers)
            }

            Section("Markdown") {
                Toggle("Markdown Styling", isOn: $markdownStyling)
            }

            #if canImport(KeyboardShortcuts)
            // Global shortcut for a blank window (#62); empty until recorded.
            Section {
                KeyboardShortcuts.Recorder(for: .openBlankWindow) {
                    Text("Quick Document")
                }
            } header: {
                Text("Keyboard Shortcuts")
            } footer: {
                Text("Opens a blank document from any app while Tilde is open.")
            }
            #endif

            #if canImport(Sparkle)
            // Off unless the user turns it on here (#77). DMG build only.
            Section {
                Toggle("Automatically Check for Updates", isOn: Binding(
                    get: { updater.automaticallyChecksForUpdates },
                    set: { updater.setAutomaticallyChecksForUpdates($0) }
                ))
            } header: {
                Text("Updates")
            } footer: {
                Text("Checks GitHub once a day. Nothing is installed without asking you.")
            }
            #endif
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(width: 380, height: height)
        .onChange(of: appearance) { _, newValue in
            newValue.apply()
        }
    }
}
