import SwiftUI
import UIKit

@main
struct WaveMusicApp: App {
    init() {
        AppSettings.registerDefaults()

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(red: 11/255, green: 11/255, blue: 14/255, alpha: 0.94)
        nav.shadowColor = .clear
        nav.titleTextAttributes = [.foregroundColor: UIColor.white]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().tintColor = UIColor(red: 254/255, green: 212/255, blue: 43/255, alpha: 1)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    if url.isFileURL {
                        LibraryStore.shared.importLocalFiles([url])
                    }
                }
        }
    }
}
