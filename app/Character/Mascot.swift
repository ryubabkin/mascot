// The moods the mascot can be in. How each looks is the chosen character's own: a scene script of that name
// (scenes/<mood>.js in its folder, assistant/characters/<id>/), which the helper turns into a film (Film.swift).
import SwiftUI

enum Mood: String, CaseIterable {
    case idle, sleeping, listening, thinking, talking, asking, error
    case working, reading, searching, writing, browsing        // what a tool is doing
    case celebrating, appearing, leaving, hiding, running      // short moments, and running about in a game
    // Passing the time with nothing to do: any scene of the character that the app doesn't call by one of the
    // names here. Which one, how long and when it fits is the scene script's own (CharacterPack.pastimes).
    case pastime
    case yawning, tired, dancing, petted, dizzy                 // noticing the Mac, and being touched
    case performing                                             // acting out a scene on the stage window, which has more room
    case coding                                                 // the builder is at work: it sits and types
    case penning                                                // writing on a sticky note beside it with a pen
    case nodding, headShake = "head-shake"                     // yes and no, when the conversation names them

    // What it wears shows only where nothing else is drawn over its head.
}

enum Mascot {
    // Room round the creature in its own window, so things that reach past it (a paper plane in flight, a
    // snowman beside it, a kite above) are not cut off. It is the whole room a scene script may draw in
    // (bridge/player.mjs: x -8 to 24, y -11 to 11, in units of 9 points, the creature standing at x 0 to 16
    // on the ground at y 9): 8 units at each side, and 21 points more above than the creature's own picture has.
    // A scene is told that room, so the window must show all of it.
    static let room = 64.0, above = 21.0
}
