import Foundation

enum AppConfiguration {
    static var apiBaseURL: URL {
        if let url = configuredBaseURL() {
            return url
        }

        return URL(string: "http://127.0.0.1:3000/api/")!
    }

    private static func configuredBaseURL() -> URL? {
        guard
            let scheme = Bundle.main.object(forInfoDictionaryKey: "ScoresAPIScheme") as? String,
            let host = Bundle.main.object(forInfoDictionaryKey: "ScoresAPIHost") as? String,
            let rawPath = Bundle.main.object(forInfoDictionaryKey: "ScoresAPIPath") as? String,
            !scheme.isEmpty,
            !host.isEmpty
        else {
            return nil
        }

        var components = URLComponents()
        components.scheme = scheme
        components.host = host

        if
            let rawPort = Bundle.main.object(forInfoDictionaryKey: "ScoresAPIPort") as? String,
            let port = Int(rawPort)
        {
            components.port = port
        }

        components.path = rawPath.hasPrefix("/") ? rawPath : "/\(rawPath)"
        return components.url
    }

    static var usesLocalScoresServer: Bool {
        guard let host = apiBaseURL.host?.lowercased() else {
            return false
        }

        return host == "127.0.0.1" || host == "localhost"
    }

    static var apiDisplayName: String {
        guard var components = URLComponents(url: apiBaseURL, resolvingAgainstBaseURL: false) else {
            return apiBaseURL.absoluteString
        }

        components.query = nil
        components.fragment = nil
        return components.string ?? apiBaseURL.absoluteString
    }
}
