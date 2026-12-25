import Foundation
import KeyboardCore
import Testing

@testable import KeyboardModel

struct LayoutTests {
    static let kinds: [InputKind] = [.text, .email, .url, .twitter, .webSearch]

    @Test func everyKeyFitsAndNoneOverlap() {
        for place in places + [Place(width: 393, isShort: false), Place(width: 320, isShort: false)] {
            let posture = Posture(width: place.width, isShort: place.isShort)
            for split in [false, true] where !split || place.width > 600 {
                for space in [Spacing(margin: 0, gaps: 0), Spacing(), Spacing(margin: 2, gaps: 1)] {
                    let metrics = Metrics(posture, split: split, spacing: space, width: place.width)
                    for layer in KeyboardLayer.allCases {
                        for kind in Self.kinds {
                            for pad in [nil, Pad.digits, .decimal(mark: ",")] {
                                let layout = KeyLayouts.layout(KeyLayoutRequest(layer: layer, kind: kind, pad: pad, isSplit: split))
                                check(KeyGrid(layout, width: place.width, metrics: metrics.grid()), place, metrics, "\(layer) \(kind) \(space)")
                            }
                        }
                    }
                }
            }
        }
    }

    private func check(_ grid: KeyGrid, _ place: Place, _ metrics: Metrics, _ name: String) {
        #expect(grid.rows.count == Metrics.rows)
        for row in grid.rows {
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

    @Test func settingsFromAnotherVersionKeepWhatTheyCan() throws {
        let saved = #"{"light":{"press":"laser","strength":0.4,"background":"wave"},"sound":false,"split":"sideways"}"#
        let settings = try Foundation.JSONDecoder().decode(Settings.self, from: Foundation.Data(saved.utf8))
        #expect(settings.light.press == .ripple)
        #expect(settings.light.background == .wave)
        #expect(settings.light.strength == 0.4)
        #expect(!settings.sound)
        #expect(settings.split == .turned)
    }

    /// Solid keys were what everybody had before the keys were drawn anew. A choice made since, or another one before, stays.
    @Test(arguments: [
        (#"{"material":"solid"}"#, Settings.Material.clearEdges), (#"{"material":"clear"}"#, .clear), ("{}", .clearEdges),
        (#"{"material":"solid","accentKeys":false}"#, .solid),
    ]) func theMaterialChosenStays(_ saved: String, _ material: Settings.Material) throws {
        #expect(try Foundation.JSONDecoder().decode(Settings.self, from: Foundation.Data(saved.utf8)).material == material)
    }
}
