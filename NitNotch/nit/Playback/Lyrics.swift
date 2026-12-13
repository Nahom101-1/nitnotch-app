//
//  Lyrics.swift
//  NitNotch
//
//  Finding and reading lyrics. Apple Music's own lyrics come first when it's the player;
//  otherwise LRCLIB (lrclib.net, free and keyless) is searched and the result whose length
//  is closest to the song's is used. Synced lyrics are LRC: `[mm:ss.xx] line`.
//

import Foundation

enum Lyrics {
    struct Line: Equatable {
        var time: Double
        var text: String
    }

    struct Found: Equatable {
        var plain = ""
        var synced: [Line] = []
    }

    // MARK: - LRC

    /// Timed lines, sorted. Metadata tags (`[ar: …]`) are skipped; a line with several
    /// timestamps appears at each; empty lines stay (they mark instrumental gaps).
    static func parse(_ lrc: String) -> [Line] {
        var lines: [Line] = []
        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw)
            var times: [Double] = []
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                guard let time = seconds(tag) else { break }
                times.append(time)
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            lines += times.map { Line(time: $0, text: text) }
        }
        return lines.sorted { $0.time < $1.time }
    }

    /// "1:02.50" → 62.5. The fraction is read as a decimal (tenths, hundredths or thousandths).
    private static func seconds(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":", maxSplits: 1)
        guard parts.count == 2, let minutes = Double(parts[0]),
              let secs = Double(parts[1]), parts[1].first?.isNumber == true else { return nil }
        return minutes * 60 + secs
    }

    /// The line being sung at `time` (the last one that has started).
    static func line(in lines: [Line], at time: Double) -> Line? {
        var low = 0, high = lines.count - 1, found: Int?
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].time <= time { found = mid; low = mid + 1 } else { high = mid - 1 }
        }
        return found.map { lines[$0] }
    }

    // MARK: - LRCLIB

    static func searchURL(title: String, artist: String) -> URL? {
        func folded(_ s: String) -> String {
            s.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: .current)
                .trimmingCharacters(in: .whitespaces)
        }
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: folded(title)),
            URLQueryItem(name: "artist_name", value: folded(artist)),
        ]
        // URLComponents leaves "+" alone, which servers read as a space
        let query = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        components?.percentEncodedQuery = query
        return components?.url
    }

    /// Searches LRCLIB; prefers results with timed lyrics, then the closest length.
    static func search(title: String, artist: String, duration: Double) async -> Found {
        guard !title.isEmpty, let url = searchURL(title: title, artist: artist),
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let results = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return Found() }
        return best(of: results, duration: duration)
    }

    static func best(of results: [[String: Any]], duration: Double) -> Found {
        func text(_ r: [String: Any], _ key: String) -> String { (r[key] as? String) ?? "" }
        func gap(_ r: [String: Any]) -> Double {
            guard duration > 0, let length = r["duration"] as? Double else { return 0 }
            return abs(length - duration)
        }
        let ranked = results.sorted { a, b in
            let aTimed = !text(a, "syncedLyrics").isEmpty, bTimed = !text(b, "syncedLyrics").isEmpty
            return aTimed != bTimed ? aTimed : gap(a) < gap(b)
        }
        guard let pick = ranked.first else { return Found() }
        return Found(plain: text(pick, "plainLyrics"), synced: parse(text(pick, "syncedLyrics")))
    }
}
