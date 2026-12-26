import KeyboardModel
import SwiftUI

/// Another look while the phone, or the app one types in, is light.
struct LightModeMenu: View {
    @Binding var settings: KeyboardModel.Settings

    var body: some View {
        Menu {
            Picker("In light mode", selection: $settings.lightLook) {
                Text("The same look").tag(String?.none)
                ForEach(settings.gallery) { Text($0.name).tag(String?.some($0.id)) }
            }
        } label: {
            Label("Light mode: \(name)", systemImage: "sun.max")
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
    }

    private var name: String { settings.lightLook.flatMap { settings.style($0)?.name } ?? String(localized: "the same") }
}
