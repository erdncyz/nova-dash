import SwiftUI
import UIKit

/// Where the touch buttons are. Shared by the HUD, the touch handling and the tutorial highlight.
@MainActor
struct ControlsLayout {
    var left, right, item, skill: CGPoint
    var turnR, itemR, skillR: CGFloat

    init(size: CGSize, insets: EdgeInsets) {
        turnR = 31.u; itemR = 38.u; skillR = 31.u
        let lead = max(insets.leading, 14.u), trail = max(insets.trailing, 14.u), bottom = max(insets.bottom, 14.u)
        let y = size.height - bottom - 4.u
        left = CGPoint(x: lead + turnR + 4.u, y: y - turnR)
        right = CGPoint(x: left.x + turnR * 2 + 14.u, y: y - turnR)
        item = CGPoint(x: size.width - trail - itemR - 4.u, y: y - itemR)
        skill = CGPoint(x: item.x - itemR - skillR - 16.u, y: y - skillR)
    }
}

/// Receives every touch during a race. Buttons react on touch down, everywhere else is "jump".
struct ControlsView: UIViewRepresentable {
    let game: RaceGame
    let layout: ControlsLayout

    func makeUIView(context: Context) -> TouchView { TouchView() }
    func updateUIView(_ v: TouchView, context: Context) { v.game = game; v.layout = layout }

    final class TouchView: UIView {
        weak var game: RaceGame?
        var layout: ControlsLayout?
        private var holds = Set<UITouch>()

        init() {
            super.init(frame: .zero)
            isMultipleTouchEnabled = true
            isExclusiveTouch = false
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let game, let l = layout, !game.paused, game.result == nil else { return }
            for t in touches {
                let p = t.location(in: self)
                func near(_ c: CGPoint, _ r: CGFloat) -> Bool { hypot(p.x - c.x, p.y - c.y) < r + 7.u }
                if near(l.item, l.itemR) { game.useItem() }
                else if near(l.skill, l.skillR), !game.isTutorial { game.useSkill() }
                else if near(l.left, l.turnR) { game.turn(-1) }
                else if near(l.right, l.turnR) { game.turn(1) }
                else { holds.insert(t); game.jump() }
            }
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
        private func lift(_ touches: Set<UITouch>) {
            holds.subtract(touches)
            if holds.isEmpty { game?.release() }
        }
    }
}
