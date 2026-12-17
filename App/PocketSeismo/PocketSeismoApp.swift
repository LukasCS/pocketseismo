import SwiftUI

@main
struct PocketSeismoApp: App {
    @State private var model = SeismoModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .onAppear { model.start() }
                .onDisappear { model.stop() }
        }
    }
}
