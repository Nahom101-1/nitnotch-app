//
//  PlaybackTests.swift
//  NitNotchTests
//

import AppKit
import Defaults
import XCTest
@testable import NitNotch

final class LineSplitterTests: XCTestCase {
    func testJoinsLinesSplitAcrossReads() {
        var splitter = LineSplitter()
        XCTAssertEqual(splitter.append(Data("{\"a\":".utf8)), [])
        XCTAssertEqual(splitter.append(Data("1}\n{\"b\":2}\n{\"c\"".utf8)).map { String(decoding: $0, as: UTF8.self) },
                       ["{\"a\":1}", "{\"b\":2}"])
        XCTAssertEqual(splitter.append(Data(":3}\n\n".utf8)).map { String(decoding: $0, as: UTF8.self) }, ["{\"c\":3}"])
    }
}

final class NowPlayingDecoderTests: XCTestCase {
    private func message(_ json: String) throws -> NowPlayingDecoder.Message {
        try XCTUnwrap(NowPlayingDecoder.message(from: Data(json.utf8)))
    }

    func testFullMessageReplacesTheState() throws {
        var before = PlayerSnapshot(bundleID: "com.spotify.client")
        before.title = "Old"
        before.isShuffled = true
        let now = Date()
        let after = NowPlayingDecoder.apply(try message("""
            {"payload":{"title":"New","artist":"A","duration":200,"elapsedTime":12,"playing":true,
             "bundleIdentifier":"com.apple.Safari","shuffleMode":1,"repeatMode":3,"playbackRate":1}}
            """), to: before, now: now)
        XCTAssertEqual(after.title, "New")
        XCTAssertEqual(after.bundleID, "com.apple.Safari")
        XCTAssertEqual(after.elapsed, 12)
        XCTAssertTrue(after.isPlaying)
        XCTAssertFalse(after.isShuffled)
        XCTAssertEqual(after.repeatMode, .all)
    }

    func testParentAppWinsOverTheReportingProcess() throws {
        let after = NowPlayingDecoder.apply(try message("""
            {"payload":{"bundleIdentifier":"com.apple.WebKit.GPU","parentApplicationBundleIdentifier":"com.apple.Safari"}}
            """), to: PlayerSnapshot(bundleID: ""))
        XCTAssertEqual(after.bundleID, "com.apple.Safari")
    }

    func testDiffKeepsWhatItDoesNotMention() throws {
        var before = PlayerSnapshot(bundleID: "com.apple.Music")
        before.title = "Song"
        before.duration = 180
        before.artwork = .data(Data([1, 2, 3]))
        let after = NowPlayingDecoder.apply(try message(#"{"payload":{"volume":0.3},"diff":true}"#), to: before)
        XCTAssertEqual(after.title, "Song")
        XCTAssertEqual(after.duration, 180)
        XCTAssertEqual(after.artwork, .data(Data([1, 2, 3])))
        XCTAssertEqual(after.volume, 0.3)
    }

    func testPausingWithoutAPositionStopsWhereItHadGot() throws {
        let start = Date()
        var before = PlayerSnapshot(bundleID: "x")
        before.duration = 300
        before.elapsed = 10
        before.reportedAt = start
        before.isPlaying = true
        let after = NowPlayingDecoder.apply(try message(#"{"payload":{"playing":false},"diff":true}"#),
                                            to: before, now: start.addingTimeInterval(5))
        XCTAssertFalse(after.isPlaying)
        XCTAssertEqual(after.position(at: start.addingTimeInterval(60)), 15, accuracy: 0.001)
    }

    func testArtworkIsBase64() throws {
        let after = NowPlayingDecoder.apply(try message(#"{"payload":{"artworkData":"AQID\n"},"diff":true}"#),
                                            to: PlayerSnapshot(bundleID: "x"))
        XCTAssertEqual(after.artwork, .data(Data([1, 2, 3])))
    }

    func testBrokenLinesAreIgnored() {
        XCTAssertNil(NowPlayingDecoder.message(from: Data("not json".utf8)))
    }
}

final class PlayerSnapshotTests: XCTestCase {
    func testPositionAdvancesOnlyWhilePlaying() {
        let start = Date()
        var s = PlayerSnapshot(bundleID: "x", duration: 100, elapsed: 20, reportedAt: start)
        XCTAssertEqual(s.position(at: start.addingTimeInterval(10)), 20)
        s.isPlaying = true
        XCTAssertEqual(s.position(at: start.addingTimeInterval(10)), 30, accuracy: 0.001)
        XCTAssertEqual(s.position(at: start.addingTimeInterval(500)), 100, "never past the end")
    }
}

final class ScriptedPlayerTests: XCTestCase {
    private func list(_ items: [NSAppleEventDescriptor]) -> NSAppleEventDescriptor {
        let list = NSAppleEventDescriptor.list()
        for (i, item) in items.enumerated() { list.insert(item, at: i + 1) }
        return list
    }

    func testReadsSpotifysReply() throws {
        let reply = list([
            NSAppleEventDescriptor(boolean: true), NSAppleEventDescriptor(string: "Song"),
            NSAppleEventDescriptor(string: "Artist"), NSAppleEventDescriptor(string: "Album"),
            NSAppleEventDescriptor(double: 42.5), NSAppleEventDescriptor(int32: 215_000),
            NSAppleEventDescriptor(boolean: false), NSAppleEventDescriptor(boolean: true),
            NSAppleEventDescriptor(int32: 70), NSAppleEventDescriptor(string: "https://i.scdn.co/image/abc"),
        ])
        let s = try XCTUnwrap(ScriptedPlayer.spotify.parse(reply))
        XCTAssertTrue(s.isPlaying)
        XCTAssertEqual(s.title, "Song")
        XCTAssertEqual(s.elapsed, 42.5)
        XCTAssertEqual(s.duration, 215, "Spotify reports milliseconds")
        XCTAssertEqual(s.repeatMode, .all)
        XCTAssertEqual(try XCTUnwrap(s.volume), 0.7, accuracy: 0.001)
        XCTAssertEqual(s.artwork, .url(URL(string: "https://i.scdn.co/image/abc")!))
    }

    func testReadsMusicsReplyWithAndWithoutArtwork() throws {
        func reply(art: NSAppleEventDescriptor) -> NSAppleEventDescriptor {
            list([
                NSAppleEventDescriptor(boolean: false), NSAppleEventDescriptor(string: "Song"),
                NSAppleEventDescriptor(string: "Artist"), NSAppleEventDescriptor(string: "Album"),
                NSAppleEventDescriptor(int32: 3), NSAppleEventDescriptor(double: 180.2),
                NSAppleEventDescriptor(boolean: true), NSAppleEventDescriptor(string: "one"),
                NSAppleEventDescriptor(int32: 40), NSAppleEventDescriptor(boolean: true), art,
            ])
        }
        let png = NSAppleEventDescriptor(descriptorType: 0x504E_4766, data: Data([9, 9]))!  // 'PNGf'
        let s = try XCTUnwrap(ScriptedPlayer.appleMusic.parse(reply(art: png)))
        XCTAssertFalse(s.isPlaying)
        XCTAssertEqual(s.elapsed, 3)
        XCTAssertEqual(s.duration, 180.2, accuracy: 0.001)
        XCTAssertEqual(s.repeatMode, .one)
        XCTAssertTrue(s.isFavorite)
        XCTAssertEqual(s.artwork, .data(Data([9, 9])))

        let missing = NSAppleEventDescriptor(typeCode: 0x6D73_6E67)  // missing value
        XCTAssertNil(try XCTUnwrap(ScriptedPlayer.appleMusic.parse(reply(art: missing))).artwork)
    }

    func testNothingPlayingIsNil() {
        XCTAssertNil(ScriptedPlayer.spotify.parse(NSAppleEventDescriptor.list()))
    }

    func testCommandsOnlyTalkToAnOpenApp() throws {
        let script = try XCTUnwrap(ScriptedPlayer.spotify.commandScript(.volume(0.456)))
        XCTAssertTrue(script.contains("if it is running"))
        XCTAssertTrue(script.contains("set sound volume to 46"))
        XCTAssertNil(ScriptedPlayer.spotify.commandScript(.favorite(true)))
        XCTAssertTrue(try XCTUnwrap(ScriptedPlayer.appleMusic.commandScript(.repeatMode(.all))).contains("song repeat to all"))
    }
}

final class LyricsTests: XCTestCase {
    func testFindsTheLineBeingSung() {
        let lines = Lyrics.parse("[00:01.00] A\n[00:05.00] B\n[00:09.00] C")
        XCTAssertNil(Lyrics.line(in: lines, at: 0.5))
        XCTAssertEqual(Lyrics.line(in: lines, at: 5)?.text, "B")
        XCTAssertEqual(Lyrics.line(in: lines, at: 100)?.text, "C")
    }

    func testPrefersTimedLyricsThenTheClosestLength() {
        let results: [[String: Any]] = [
            ["plainLyrics": "plain only", "syncedLyrics": "", "duration": 200.0],
            ["plainLyrics": "far", "syncedLyrics": "[00:01.00] far", "duration": 260.0],
            ["plainLyrics": "near", "syncedLyrics": "[00:01.00] near", "duration": 201.0],
        ]
        XCTAssertEqual(Lyrics.best(of: results, duration: 200).plain, "near")
    }
}

final class MusicSourceSettingTests: XCTestCase {
    func testRemovedYouTubeMusicSettingReadsAsNowPlaying() {
        let key = Defaults.Key<MediaControllerType>("musicSourceMigrationTest", default: .nowPlaying)
        UserDefaults.standard.set("YouTube Music", forKey: key.name)
        defer { UserDefaults.standard.removeObject(forKey: key.name) }
        XCTAssertEqual(Defaults[key], .nowPlaying)
    }
}
