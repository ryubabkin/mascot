// What the mascot can do by name: the moods and pastimes the app's own moments use, each a scene script of
// the chosen character. The conversation names them in its stage line; the scene writer only writes new ones.
import Foundation

enum Repertoire {
    // When a scene fits, in its own words: told with each scene; nothing here decides by them.
    static let tags = ["any", "morning", "day", "evening", "night", "spring", "summer", "autumn", "winter", "hot", "warm", "cold", "rain", "snow", "sunny"]
    // The app's moments that can use a kept scene from the sketchbook. A scene in use can't be taken out.
    static let events = ["goodbye", "celebration", "timer"]
    static let shown = 4.0                 // seconds a built-in pose is shown when asked for

    static let pastimeUse = "passing the time when nothing is going on"
}
