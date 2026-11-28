import Foundation
import Vision

let screenshot = URL(fileURLWithPath: CommandLine.arguments[1])
let request = VNRecognizeTextRequest()
request.recognitionLevel = .accurate
try VNImageRequestHandler(url: screenshot).perform([request])

let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
let visible = text.joined(separator: " ").lowercased()
let expectedTeams = ["bills", "lakers", "warriors", "dodgers", "oklahoma", "texas", "baylor", "kansas"]
guard visible.contains("tinysports"), visible.contains("live"),
      expectedTeams.contains(where: { visible.contains($0) }) else {
    print("::error::Expected TinySports Live and a fixture team on screen. Saw: \(text)")
    exit(1)
}

print("Verified that a game from the fixture feed reached the native Live screen.")
