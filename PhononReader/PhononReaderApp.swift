import SwiftUI

@main
struct PhononReaderApp: App {
    @State private var model = ReaderModel()
    var body: some Scene {
        WindowGroup {
            ReaderView(model: model)
                .tint(Color.accentColor)
                .task { await model.prepare() }
        }
    }
}
