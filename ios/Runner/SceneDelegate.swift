import UIKit
import Flutter

class SceneDelegate: FlutterSceneDelegate {
    override func sceneDidEnterBackground(_ scene: UIScene) {
        super.sceneDidEnterBackground(scene)
        print("sceneDidEnterBackground")
        let isBlurredInRecentTasks = UserDefaults.standard.bool(forKey: "flutter.blurredInRecentTasks")
        print("isBlurredInRecentTasks :", isBlurredInRecentTasks)
        if isBlurredInRecentTasks {
            SecurityBlurEffect.addBlurEffect(to: window)
        }
    }

    override func sceneDidBecomeActive(_ scene: UIScene) {
        super.sceneDidBecomeActive(scene)
        print("sceneDidBecomeActive")
        SecurityBlurEffect.removeBlurEffect(from: window)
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

    override func sceneWillEnterForeground(_ scene: UIScene) {
        super.sceneWillEnterForeground(scene)
        print("sceneWillEnterForeground")
        SecurityBlurEffect.removeBlurEffect(from: window)
    }
}
