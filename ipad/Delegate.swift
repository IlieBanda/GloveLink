import SteamLauncherKit
import SwiftUI
import UIKit

/// Hands the system's background download events to the chunk fetcher.
final class AppDelegate: NSObject, UIApplicationDelegate {
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    LauncherModel.backgroundFetcher.activate()
    return true
  }

  func application(
    _ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    guard identifier == LauncherModel.backgroundFetcher.identifier else {
      return completionHandler()
    }
    LauncherModel.backgroundFetcher.handleEvents(completion: completionHandler)
  }
}
