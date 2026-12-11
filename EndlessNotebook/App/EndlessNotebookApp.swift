import SwiftUI

@main
struct EndlessNotebookApp: App {
    var body: some Scene {
        WindowGroup {
            PlaceholderView()
        }
    }
}

/// Temporary first screen until the endless page lands.
struct PlaceholderView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "infinity")
                .font(.system(size: 48, weight: .semibold))
            Text("Endless Notebook")
                .font(.title2.weight(.semibold))
            Text("The endless page is on its way.")
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
