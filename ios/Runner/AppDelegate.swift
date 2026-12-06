import Flutter
import UIKit
import app_links

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    // The existing app_links plugin receives warm links through Flutter's
    // app-delegate fallback. Cold links arrive in these connection options.
    let initialURL = connectionOptions.urlContexts.first?.url
      ?? connectionOptions.userActivities.compactMap(\.webpageURL).first
    if let initialURL = initialURL {
      AppLinks.shared.handleLink(url: initialURL)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
