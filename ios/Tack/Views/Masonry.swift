import SwiftUI

enum Tile: Identifiable {
    static let placeholderAspect = 220.0 / 280.0

    case placeholder(String, label: String)
    case item(BoardItem)

    var id: String {
        switch self {
        case .placeholder(let id, _): id
        case .item(let item): item.id
        }
    }

    var relativeHeight: Double {
        switch self {
        case .placeholder: 1 / Self.placeholderAspect
        case .item(let item):
            item.product == nil ? 0.5 : 1 / cardAspect(item) + 0.25
        }
    }
}

struct MasonryColumn: Identifiable {
    let id: Int
    var tiles: [Tile] = []
    var height = 0.0
}

func masonry(_ tiles: [Tile], columnCount: Int) -> [MasonryColumn] {
    var columns = (0..<columnCount).map { MasonryColumn(id: $0) }
    for tile in tiles {
        let shortest = columns.indices.min { columns[$0].height < columns[$1].height }!
        columns[shortest].tiles.append(tile)
        columns[shortest].height += tile.relativeHeight
    }
    return columns
}

func cardAspect(_ item: BoardItem) -> Double {
    min(max(item.width / max(item.height, 1), 0.5), 1.6)
}
