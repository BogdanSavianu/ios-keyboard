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
                let metrics = Metrics(posture, split: split)
                for layer in KeyboardLayer.allCases {
                    for kind in Self.kinds {
                        for pad in [nil, Pad.digits, .decimal(mark: ",")] {
                            let layout = KeyLayouts.layout(
                                KeyLayoutRequest(layer: layer, kind: kind, pad: pad, isSplit: split))
                            let grid = KeyGrid(layout, width: place.width, metrics: metrics.grid())
                            #expect(grid.rows.count == Metrics.rows)
                            for row in grid.rows {
                                for (one, next) in zip(row, row.dropFirst()) {
                                    #expect(one.frame.x + one.frame.width <= next.frame.x + 0.01, "\(place) \(kind)")
                                }
                                #expect(row.first!.frame.x >= -0.01)
                                #expect(row.last!.frame.x + row.last!.frame.width <= place.width + 0.01, "\(place) \(layer) \(kind)")
                                #expect(row.allSatisfy { $0.frame.width >= 24 }, "\(place) \(kind)")
                                #expect(row.last!.frame.y + row.last!.frame.height <= metrics.keysHeight)
                            }
                        }
                    }
                }
            }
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
