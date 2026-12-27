import Foundation
import Photos

enum SwipeDecision: String, Codable, CaseIterable {
    case keep
    case delete
    case later

    var label: String {
        switch self {
        case .keep: return "Keep"
        case .delete: return "Delete"
        case .later: return "Decide Later"
        }
    }
}

enum PhotoBucketFilter: String, CaseIterable, Identifiable {
    case unreviewed = "To Sort"
    case later = "Decide Later"
    case screenshots = "Screenshots"
    case all = "All Photos"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .unreviewed: return "rectangle.stack"
        case .later: return "clock.arrow.circlepath"
        case .screenshots: return "camera.viewfinder"
        case .all: return "photo.on.rectangle.angled"
        }
    }
}

struct SwipeHistoryEntry: Identifiable {
    let id = UUID()
    let assetID: String
    let previousDecision: SwipeDecision?
    let newDecision: SwipeDecision
    let previousIndex: Int
}

struct PhotoAssetInfo: Identifiable, Equatable {
    let asset: PHAsset

    var id: String { asset.localIdentifier }

    var creationDateText: String {
        guard let date = asset.creationDate else { return "Unknown date" }
        return Self.dateFormatter.string(from: date)
    }

    var resolutionText: String {
        "\(asset.pixelWidth) × \(asset.pixelHeight)"
    }

    var isScreenshot: Bool {
        asset.mediaSubtypes.contains(.photoScreenshot)
    }

    var isLivePhoto: Bool {
        asset.mediaSubtypes.contains(.photoLive)
    }

    var isPortraitDepth: Bool {
        asset.mediaSubtypes.contains(.photoDepthEffect)
    }

    var badges: [String] {
        var result: [String] = []
        if isScreenshot { result.append("Screenshot") }
        if isLivePhoto { result.append("Live") }
        if isPortraitDepth { result.append("Portrait") }
        if asset.isFavorite { result.append("Favorite") }
        return result
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    static func == (lhs: PhotoAssetInfo, rhs: PhotoAssetInfo) -> Bool {
        lhs.asset.localIdentifier == rhs.asset.localIdentifier
    }
}
