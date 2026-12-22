import Foundation

// Compile alongside Download.swift and YtdlpService.swift, without the GUI.
struct LanguageService {
    func s(_ key: String) -> String { key }
}

@main
struct YouTubeCompatibility {
    @MainActor static func main() async throws {
        for host in ["youtu.be", "music.youtube.com", "www.youtube-nocookie.com", "YOUTUBE.COM"] {
            precondition(YtdlpService.isYouTube("https://\(host)/example"))
        }
        for host in ["notyoutube.com", "youtu.be.example.org", "example.org/youtube.com"] {
            precondition(!YtdlpService.isYouTube("https://\(host)/example"))
        }

        let warning = "WARNING: [youtube] n challenge solving failed: Some formats may be missing."
        let unavailable = "ERROR: [youtube] Requested format is not available."
        precondition(!YtdlpService.isYouTubeChallengeFailure(warning))
        precondition(!YtdlpService.isYouTubeChallengeFailure(unavailable))
        precondition(YtdlpService.isYouTubeChallengeFailure(warning + "\n" + unavailable))

        // Exercise both subprocess paths without network access or browser data.
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: directory) }
        for name in ["yt-dlp", "deno", "ffmpeg", "ffprobe"] {
            let script = """
            #!/bin/sh
            case "$*" in
                *--version*) echo "2026.12.12"; exit 0 ;;
                *--dump-single-json*) echo '{"id":"test","title":"Example"}'; exit 0 ;;
            esac
            echo '\(warning)' >&2
            echo '\(unavailable)' >&2
            exit 1
            """
            let file = directory.appendingPathComponent(name)
            try script.write(to: file, atomically: true, encoding: .utf8)
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        }

        let service = YtdlpService(appSupport: directory)
        let url = "https://www.youtube.com/watch?v=example"
        let metadata = try await service.fetchInfo(url: url)
        precondition(metadata.id == "test" && service.updateError == nil)
        var options = DownloadOptions.default
        options.saveFolder = directory
        do {
            _ = try await service.download(url: url, options: options, onProcessCreated: { _ in },
                                           onProgress: { _, _, _ in }, onOutput: { _ in })
            fatalError("Expected a YouTube challenge failure")
        } catch YtdlpError.youtubeChallenge {
            print("YouTube compatibility checks passed")
        }
    }
}
