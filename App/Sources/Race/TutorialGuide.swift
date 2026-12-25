import Foundation
import NovaCore

/// Walks a new player around the moon base: shows a tip, pauses until the right button is pressed, checks the result.
@MainActor
final class TutorialGuide {
    enum Control: Equatable { case turn, item }
    struct Tip: Equatable { var text: String, control: Control? }
    private enum Wait { case none, tap, use }

    private struct Step {
        var text: String
        var wait = Wait.none
        var control: Control?
        var slow = false
        var enter: () -> Void = {}
        var at: () -> Bool
        var done: () -> Bool
    }

    private(set) var tip: Tip?
    /// The race stands still until the player acts.
    private(set) var waiting = false
    var slow: Bool { armed && steps.indices.contains(index) && steps[index].slow }

    private var steps: [Step] = []
    private var index = 0, armed = false, t = 0.0, wentLeft = false, wentRight = false, started = false

    init(_ p: Racer) {
        func col(_ c: Double) -> Bool { p.x > c * TILE }
        let bottom = { p.y > 15 * TILE }, top = { p.y < 8 * TILE }
        steps = [
            Step(text: L("Karakterin kendisi koşar. Sen yalnızca doğru anda dokun.", "Your character runs on its own. Just tap at the right moment."),
                 at: { [unowned self] in started }, done: { [unowned self] in col(14) || t > 4 }),
            Step(text: L("Ekrana dokun ve çukurun üstünden zıpla!", "Tap the screen to jump over the gap!"), wait: .tap,
                 at: { bottom() && p.grounded && col(15.4) }, done: { p.grounded && col(19.5) }),
            Step(text: L("Basamağa da zıpla. Dokun!", "Now jump onto the step. Tap!"), wait: .tap,
                 at: { bottom() && p.grounded && col(21.3) }, done: { col(25.5) }),
            Step(text: L("Geri dönebilirsin: önce sol alttaki ◀ okuna, sonra ▶ okuna bas.", "You can turn around: press ◀ at the bottom left, then ▶."), control: .turn, slow: true,
                 at: { bottom() && p.grounded && col(27) }, done: { [unowned self] in wentLeft && wentRight }),
            Step(text: L("Mor bölgede yerçekimi düşük: uzun zıplarsın. Havada basılı tutarsan süzülürsün. Dokun!", "Gravity is low in the purple zone, so you jump far. Hold in mid-air to glide. Tap!"), wait: .tap,
                 at: { bottom() && p.grounded && col(36.5) }, done: { p.grounded && col(46) }),
            Step(text: L("Bir Kuyruklu Yıldız kazandın! Sağ alttaki butona basıp gücü kullan.", "You got a Comet! Press the button at the bottom right to use it."), wait: .use, control: .item,
                 enter: { p.item = .comet },
                 at: { bottom() && col(46.5) && !col(53) }, done: { [unowned self] in p.item != .comet && p.comet <= 0 && t > 0.5 }),
            Step(text: L("Duvara değdiğin anda dokun ve karşı duvara sek. Böylece bacadan tırman!", "Tap as you touch a wall to bounce to the other side. That's how you climb!"),
                 at: { bottom() && col(54) }, done: { top() && p.grounded }),
            Step(text: L("Plazmaya düşersen son kontrol noktasından devam edersin. Çukurda zıpla!", "If you fall into the plasma, you restart from the last checkpoint. Jump the gap!"),
                 at: { top() && !col(47) }, done: { top() && !col(38) }),
            Step(text: L("Harika! Şimdi soldan aşağı düş ve başlangıç çizgisini geç.", "Great! Now drop down on the left and cross the start line."),
                 at: { top() && !col(30) }, done: { p.finished }),
        ]
    }

    func tick(_ dt: Double, input: inout RacerInput, started: Bool) {
        self.started = started
        guard steps.indices.contains(index) else { return }
        let s = steps[index]
        if armed, s.control == .turn { // presses before the tip do not count
            if input.turnTo == -1 { wentLeft = true }
            if input.turnTo == 1, wentLeft { wentRight = true }
        }
        if waiting {
            if (s.wait == .tap && input.jumpPressed) || (s.wait == .use && input.usePressed) { waiting = false }
            if s.wait != .tap { input.jumpPressed = false }
            return
        }
        if !armed {
            if !s.at() {
                // already past this spot: continue with the first later step that fits
                if let k = steps.indices.first(where: { $0 > index && steps[$0].wait != .use && steps[$0].at() }) { index = k }
                return
            }
            if s.wait == .tap, s.done() { index += 1; return } // jumped early and already made it
            armed = true; t = 0
            s.enter()
            tip = Tip(text: s.text, control: s.control)
            if s.wait != .none { waiting = true; input = RacerInput() }
            return
        }
        t += dt
        if s.done() { index += 1; armed = false; tip = nil }
    }

    /// Show the jump tip again after a fall.
    func died() { if armed, steps.indices.contains(index), steps[index].wait == .tap { armed = false; tip = nil } }
}
