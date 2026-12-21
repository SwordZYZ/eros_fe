import UIKit
import Flutter

class SceneDelegate: FlutterSceneDelegate {
    // Legacy plugins still look up the main window through UIApplicationDelegate.
    private weak var syncedWindow: UIWindow?

    override func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        // Flutter checks for a pre-existing app window to migrate during connection.
        super.scene(scene, willConnectTo: session, options: connectionOptions)
        syncAppDelegateWindow(for: scene)
    }

    override func sceneDidDisconnect(_ scene: UIScene) {
        if let syncedWindow, let appDelegate = UIApplication.shared.delegate as? AppDelegate,
           appDelegate.window === syncedWindow {
            appDelegate.window = nil
        }
        syncedWindow = nil
        super.sceneDidDisconnect(scene)
    }

    private func mainWindow(for scene: UIScene) -> UIWindow? {
        guard scene.session.role == .windowApplication,
              let windowScene = scene as? UIWindowScene else { return nil }
        if let window, window.windowScene === windowScene {
            return window
        }
        return windowScene.windows.first { $0.rootViewController is FlutterViewController }
    }

    private func syncAppDelegateWindow(for scene: UIScene) {
        guard let window = mainWindow(for: scene),
              let appDelegate = UIApplication.shared.delegate as? AppDelegate else { return }
        appDelegate.window = window
        syncedWindow = window
    }

    override func sceneDidEnterBackground(_ scene: UIScene) {
        super.sceneDidEnterBackground(scene)
        if UserDefaults.standard.bool(forKey: "flutter.blurredInRecentTasks") {
            SecurityBlurEffect.addBlurEffect(to: mainWindow(for: scene))
        }
    }

    override func sceneWillEnterForeground(_ scene: UIScene) {
        super.sceneWillEnterForeground(scene)
        SecurityBlurEffect.removeBlurEffect(from: mainWindow(for: scene))
    }

    override func sceneDidBecomeActive(_ scene: UIScene) {
        super.sceneDidBecomeActive(scene)
        syncAppDelegateWindow(for: scene)
        SecurityBlurEffect.removeBlurEffect(from: mainWindow(for: scene))
        notifyWindowLayoutChanged()
    }

    @available(iOS 26.0, *)
    override func windowScene(_ windowScene: UIWindowScene, didUpdateEffectiveGeometry previousGeometry: UIWindowScene.Geometry) {
        notifyWindowLayoutChanged()
    }

    private func notifyWindowLayoutChanged() {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        // Keep the last Flutter surface at its native scale
        // while UIKit has new bounds but the next frame is still rendering.
        if let controller = window?.rootViewController as? FlutterViewController,
           let layer = controller.viewIfLoaded?.layer,
           layer.contentsGravity != .center {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.contentsGravity = .center
            CATransaction.commit()
        }
        (UIApplication.shared.delegate as? AppDelegate)?.notifyWindowLayoutChanged()
    }
}
