// Performances: the mascot acts something out. The conversation names the scene in its stage line
// (bridge/stage-filter.mjs); the scene writer (bridge/writer.mjs) writes a new one when asked. Here is what
// is shown, and how long things may take.
import Foundation

struct Performance: Equatable {
    var name: String            // what it shows: "front flip", "victory dance"
    var about = ""              // one sentence
    var when = ["any"]          // when it fits (Repertoire.tags)
    var mood: Mood? = nil       // one of the character's own moods or pastimes, shown in its own window
    var seconds: Double? = nil  // for a pastime (mood .pastime, named by "name"): how long its scene says it is
    // A scene from the sketchbook, played on the stage from its film.
    struct Scene: Equatable { var script: String, film: Film }
    var scene: Scene? = nil

    var duration: Double { scene.map(\.film.seconds) ?? mood.map { _ in seconds ?? Repertoire.shown } ?? 0 }

    static func cleanName(_ name: String) -> String? {
        let clean = name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.range(of: "^[a-z][a-z' -]{0,29}$", options: .regularExpression) != nil && clean.split(separator: " ").count <= 4 && clean != "none" ? clean : nil
    }
}

// MARK: - When

enum Stage {
    static let filmLate = 6.0           // a kept scene whose film takes longer than this is not played
    static let waitsFor = 20.0          // a new scene that came while it was listening is played if it is free this soon
    static let reactTime = 6.0          // a stroke or shake this soon after a scene is told to the session as being about it

    // Tools whose answers can't hold anything private. After any other, nothing is acted out
    // unasked until a new conversation: later replies and notes may repeat what was read.
    // desktop and move are not here: they tell which apps have windows open.
    static let harmlessTools: Set<String> = ["mcp__mac__draw_marks", "mcp__mac__local_weather", "mcp__mac__random_place", "mcp__mac__clear_marks", "mcp__mac__find_on_screen", "WebSearch", "WebFetch", "ToolSearch", "mcp__mac__look_up", "mcp__mac__show_link", "mcp__mac__render_view", "mcp__mac__show_card",
        "mcp__mac__scene_rule", "mcp__mac__mac_control", "mcp__mac__focus", "mcp__mac__timer", "mcp__mac__open_map", "mcp__mac__task_folders", "mcp__mac__watch_manage", "mcp__mac__start_game", "mcp__mac__open_app"]

    // What sends a few of the model's words out (a place, a topic): free in the conversation itself, as web
    // search is in Claude Code (that one never reaches the app unless the user's own ask rule sends it, then a card).
    static let freeOut: Set<String> = ["mcp__mac__open_map", "mcp__mac__look_up"]
}
