//
//  SecurityBlurEffect.swift
//  Runner
//
//  Created by 三夜 on 2021/2/9.
//

import UIKit

public class SecurityBlurEffect {
    private static let blurViewTag = 19999

    private class func blurViews(in window: UIWindow) -> [UIVisualEffectView] {
        window.subviews.compactMap { view in
            view.tag == blurViewTag ? view as? UIVisualEffectView : nil
        }
    }

    class func addBlurEffect(to window: UIWindow?) {
        guard let window else { return }
        if let existing = blurViews(in: window).first {
            existing.frame = window.bounds
            window.bringSubviewToFront(existing)
            return
        }

        let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
        blurView.tag = blurViewTag
        blurView.alpha = 0.99
        blurView.frame = window.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.backgroundColor = .clear
        window.addSubview(blurView)
    }

    class func removeBlurEffect(from window: UIWindow?) {
        guard let window else { return }
        for view in blurViews(in: window) {
            view.removeFromSuperview()
        }
    }
}
