// Places on a map: Google Maps in the browser, or Apple's Maps app, as chosen in Settings. Asked for
// directly, it opens at once. After an answer about a place it offers to show it. Only the place's
// name (and, for Apple, the position a lookup found) goes to the chosen company, and only when asked. For a
// Street View that the place itself doesn't have, its position goes to Apple's walking directions (StreetView.swift).
import Foundation

// A place a lookup found, which can be shown on the map.
struct Place: Equatable {
    enum Service: String {
        case google, apple
        static var chosen: Service { Service(rawValue: UserDefaults.standard.string(forKey: "maps") ?? "") ?? .google }
    }

    var name: String
    var latitude: Double? = nil, longitude: Double? = nil

    static let offered = 60.0       // seconds a spoken "yes" still means the map

    func link(_ service: Service = .chosen) -> URL? {
        var parts = URLComponents()
        switch service {
        case .google:           // Google's documented search link; it finds the place by name
            parts.scheme = "https"; parts.host = "www.google.com"; parts.path = "/maps/search/"
            parts.queryItems = [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "query", value: name)]
            parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        case .apple:
            parts.scheme = "maps"; parts.host = ""
            parts.queryItems = [URLQueryItem(name: "q", value: name)]
            if let latitude, let longitude, abs(latitude) <= 90, abs(longitude) <= 180 {
                parts.queryItems?.append(URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"))
            }
        }
        return parts.url
    }
}
