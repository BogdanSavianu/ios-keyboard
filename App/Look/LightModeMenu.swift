import KeyboardModel
import SwiftUI

/// Another look while the phone, or the app one types in, is light.
struct LightModeMenu: View {
    @Binding var settings: KeyboardModel.Settings

    var body: some View {
        Menu {
            Picker("In light mode", selection: $settings.lookInLight) {
                Text("The same look").tag(settings.look)
                ForEach(settings.gallery.filter { $0.id != settings.look }) { Text($0.name).tag($0.id) }
            }
        } label: {
            Label("Light mode: \(name)", systemImage: "sun.max").chip()
        }
        .buttonStyle(.plain)
    }

    private var name: String {
        settings.lookInLight == settings.look ? String(localized: "the same") : settings.style(settings.lookInLight)?.name ?? ""
    }
}
