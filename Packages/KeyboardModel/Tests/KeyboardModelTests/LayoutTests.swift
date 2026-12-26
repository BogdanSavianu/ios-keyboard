import Foundation
import KeyboardCore
import Testing

@testable import KeyboardModel

struct LayoutTests {
    static let kinds: [InputKind] = [.text, .email, .url, .twitter, .webSearch]

    @Test func everyKeyFitsAndNoneOverlap() {
        for place in places + [Place(width: 393, isShort: false), Place(width: 320, isShort: false)] {
            let posture = Posture(width: place.width, isShort: place.isShort)
            for (split, compact) in [(false, 0.0), (true, 0), (true, 0.5), (true, 1)] where !split || place.width > 600 {
                for space in [Spacing(margin: 0, gaps: 0), Spacing(), Spacing(margin: 2, gaps: 1)] {
                    for layer in KeyboardLayer.allCases {
                        for kind in Self.kinds {
                            for request in Self.requests(KeyLayoutRequest(layer: layer, kind: kind, isSplit: split)) {
                                let metrics = Metrics(
                                    posture, split: split, compact: compact, spacing: space, width: place.width, shortRows: request.shortRows)
                                let grid = KeyGrid(KeyLayouts.layout(request), width: place.width, metrics: metrics.grid())
                                check(grid, request, place, metrics, "\(layer) \(kind) \(space)")
                            }
                        }
                    }
                }
            }
        }
    }

    /// For digits only, with each of the upper rows, and as a calculator.
    private static func requests(_ plain: KeyLayoutRequest) -> [KeyLayoutRequest] {
        func with(_ change: (inout KeyLayoutRequest) -> Void) -> KeyLayoutRequest {
            var request = plain
            change(&request)
            return request
        }
        let most = Array(KeyTool.allCases.prefix(KeyTool.most))
        return [
            plain, with { $0.pad = .digits }, with { ($0.pad, $0.tools) = (.decimal(mark: ","), most) }, with { $0.tools = most },
            with { $0.hasNumberRow = true }, with { ($0.tools, $0.hasNumberRow) = ([.close], true) },
            with { ($0.tools, $0.panel) = (most, .calculator) }, with { ($0.tools, $0.panel) = (most, .clipboard) },
        ]
    }

    private func check(_ grid: KeyGrid, _ request: KeyLayoutRequest, _ place: Place, _ metrics: Metrics, _ name: String) {
        #expect(grid.rows.count == Metrics.rows + request.shortRows)
        for row in grid.rows where !row.isEmpty {
            for (one, next) in zip(row, row.dropFirst()) {
                #expect(one.frame.x + one.frame.width <= next.frame.x + 0.01, "\(place) \(name)")
            }
            #expect(row.first!.frame.x >= -0.01)
            #expect(row.last!.frame.x + row.last!.frame.width <= place.width + 0.01, "\(place) \(name)")
            // 320 points is the smallest iPhone with everything drawn larger.
            #expect(row.allSatisfy { $0.frame.width >= (place.width < 390 ? 22 : 26) }, "\(place) \(name)")
            #expect(row.last!.frame.y + row.last!.frame.height <= metrics.keysHeight)
        }
    }

    /// Thumbs know where the rows are: more space makes the keys smaller, and moves none up or down.
    @Test func theRowsStayWhereTheyAre() {
        for posture in Posture.allCases {
            let none = Metrics(posture, split: false, spacing: Spacing(margin: 0, gaps: 0))
            let most = Metrics(posture, split: false, spacing: Spacing(margin: 2, gaps: 1))
            #expect(none.keysHeight == most.keysHeight)
            #expect(abs(none.topInset + none.keyHeight / 2 - most.topInset - most.keyHeight / 2) < 0.001)
            #expect(abs(none.keyHeight + none.rowGap - most.keyHeight - most.rowGap) < 0.001)
        }
    }

    @Test func theFieldDecidesTheKeysBesideSpace() {
        func keys(_ kind: InputKind) -> [String] {
            KeyLayouts.layout(KeyLayoutRequest(kind: kind)).rows[3].compactMap {
                if case .key(let key) = $0 { Theme.name(of: key) } else { nil }
            }
        }
        #expect(keys(.text) == ["layer", "globe", "emoji", "space", "return"])
        #expect(keys(.email) == ["layer", "globe", "emoji", "space", "@", ".", "return"])
        #expect(keys(.url) == ["layer", "globe", "emoji", ".", "/", ".com", "return"])
    }

    @Test func theOpenPhoneTurnedHasAHalfForEachThumb() {
        let board = Board.plain(Field(), places[3])
        let row = board.grid.rows[0]
        let gap = zip(row, row.dropFirst()).map { $1.frame.x - $0.frame.x - $0.frame.width }.max()!
        #expect(gap > 120)
        #expect(row[4].key.action == .character("t"))
        #expect(row[5].key.action == .character("y"))
        // The middle is no dead zone.
        #expect(board.key(atX: 395, y: row[4].frame.midY) != nil)
    }

    /// The knob draws both halves back to the edges, and thumbs reach less far.
    @Test func compactHalvesEndEarlier() {
        func reach(_ compact: Double, at place: Place) -> (left: Double, right: Double, width: Double) {
            var settings = KeyboardModelTests.plain
            (settings.compact, settings.split) = (compact, .open)
            let board = Board.plain(Field(), place, settings: settings)
            let row = board.grid.rows[0]
            return (row[4].frame.x + row[4].frame.width, place.width - row[5].frame.x, row[0].frame.width)
        }
        for place in [places[2], places[3]] {
            let (wide, half, least) = (reach(0, at: place), reach(0.5, at: place), reach(1, at: place))
            #expect(least.left < half.left && half.left < wide.left)
            #expect(abs(least.left - least.right) < 0.01)
            // Never narrower than on the folded phone.
            #expect(least.width >= 35.9)
        }
        #expect(reach(0, at: places[3]).left - reach(1, at: places[3]).left > 80)
    }

    /// Wide and compact halves are aimed at another way.
    @Test func compactHalvesAreLearnedApart() {
        #expect(Board.signature(.openTurned, split: true) == "openTurned-split-letters")
        #expect(Board.signature(.openTurned, split: true, isCompact: true, rows: .tools) == "openTurned-split+compact+tools-letters")
        var settings = Settings()
        #expect(settings.compact == 0 && settings.isUsual(.keys))
        settings.compact = 0.7
        #expect(!settings.isUsual(.keys))
        settings.reset(.keys)
        #expect(settings.compact == 0)
    }

    @Test func settingsFromAnotherVersionKeepWhatTheyCan() throws {
        let saved = #"{"light":{"press":"laser","strength":0.4,"background":"wave"},"sound":false,"split":"sideways"}"#
        let settings = try Foundation.JSONDecoder().decode(Settings.self, from: Foundation.Data(saved.utf8))
        for isDark in [false, true] {
            let light = settings.style(dark: isDark).light
            #expect(light.press == .ripple)
            #expect(light.background == .wave)
            #expect(light.strength == 0.4)
        }
        #expect(!settings.sound)
        #expect(settings.split == .turned)
    }

    /// Solid keys were what everybody had before the keys were drawn anew. A choice made since, or another one before, stays.
    @Test(arguments: [
        (#"{"material":"solid"}"#, Settings.Material.clearEdges), (#"{"material":"clear"}"#, .clear), ("{}", .clearEdges),
        (#"{"material":"solid","accentKeys":false}"#, .solid),
    ]) func theMaterialChosenStays(_ saved: String, _ material: Settings.Material) throws {
        #expect(try Foundation.JSONDecoder().decode(Settings.self, from: Foundation.Data(saved.utf8)).style(dark: true).material == material)
    }
}
