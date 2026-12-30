import Foundation

/// The SF Symbol that shows this direction.
public func maneuverSymbol(_ instruction: String) -> String {
    let whole = instruction.lowercased()
    // The road name follows "onto". Wright Street is not a right turn.
    let text = whole.range(of: " onto ").map { String(whole[..<$0.lowerBound]) } ?? whole
    if text.contains("arriv") { return "flag.checkered" }
    if text.contains("roundabout") || text.contains("rotary") { return "arrow.triangle.2.circlepath" }
    if text.contains("uturn") || text.contains("u-turn") { return "arrow.uturn.down" }
    if text.contains("left") { return "arrow.turn.up.left" }
    if text.contains("right") { return "arrow.turn.up.right" }
    return "arrow.up"
}
