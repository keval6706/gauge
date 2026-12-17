import SwiftUI

/// The "Updates" group of Settings → General: the automatic-check switch, and the
/// version and last-check line with "Check Now".
struct UpdatesSettingsSection: View {
    @Environment(UpdatesModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section("Updates") {
            Toggle("Automatically check for updates", isOn: $model.automaticallyChecks)
                .disabled(!model.isConfigured)
            LabeledContent {
                Button("Check Now", action: model.checkNow)
                    .centeredInFormRow()
                    .disabled(!model.canCheckNow)
            } label: {
                Text(model.statusLine)
                    .foregroundStyle(.secondary)
            }
        }
        // The last-check time may have moved on since the window last showed it.
        .onAppear { model.refresh() }
    }
}
