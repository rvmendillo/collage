import CollageKit
import SwiftUI

@main struct CollageMain: App {
    @State private var store = ProjectStore()
    var body: some Scene {
        WindowGroup { HomeView().environment(store) }
    }
}

enum Route: Hashable { case editor(UUID), auto, gallery }
