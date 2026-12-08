import SwiftUI
import UIKit

// Full-screen SwiftUI presentations (the launcher) follow the game's orientation policy: every orientation, so the app's list decides, unless Rotation locks it (front_ios.m dm_rotation_vc_mask).
final class DmHostingController<Content: View>: UIHostingController<Content> {
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { dm_rotation_vc_mask() }

    // iOS turns a tap near the status bar into "scroll the front scroll view to the top", and UIKit decides what counts as
    // "near" from the scroll view's own frame, not from the bar. The game page is one scrolling column on the right, so the
    // whole top of that column is the region: a tap meant for the "User" row a little under the bar there never reaches the
    // row, it scrolls the page instead -- and any control dragged into that band does the same (坤哥 2026-12-08: the row only
    // answered once the page had been dragged up until it left the band; "如果真的是这样的话，应该关闭整个功能就可以了").
    // UIKit only fires the gesture when exactly one visible scroll view allows it, so turning it off on all of them is what
    // stops it for good. Run on every layout: SwiftUI builds the inner scroll views after the controller's own views exist,
    // and a pushed page or a sheet brings new ones.
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        dm_off_scrolls_to_top(view)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        dm_off_scrolls_to_top(view)
    }

    private func dm_off_scrolls_to_top(_ v: UIView) {
        if let s = v as? UIScrollView { s.scrollsToTop = false }
        for sub in v.subviews { dm_off_scrolls_to_top(sub) }
    }
}
