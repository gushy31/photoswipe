import Foundation
import Photos
import SwiftUI
import UIKit

@MainActor
final class PhotoLibraryManager: NSObject, ObservableObject, PHPhotoLibraryChangeObserver {
    @Published private(set) var authorizationStatus: PHAuthorizationStatus = .notDetermined
    @Published private(set) var allAssets: [PhotoAssetInfo] = []
    @Published private(set) var currentDeck: [PhotoAssetInfo] = []
    @Published private(set) var decisions: [String: SwipeDecision] = [:]
    @Published private(set) var undoStack: [SwipeHistoryEntry] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isDeletingTrash = false
    @Published var errorMessage: String?

    @Published var activeFilter: PhotoBucketFilter = .unreviewed {
        didSet { rebuildDeck() }
    }

    @Published var sortNewestFirst: Bool = true {
        didSet { loadAssets() }
    }

    private let cachingManager = PHCachingImageManager()
    private var cachedAssetIDs: Set<String> = []
    private let cardTargetSize = CGSize(width: 1200, height: 1600)

    private var decisionsFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let folder = appSupport.appendingPathComponent("PhotoSwipe", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("decisions.json")
    }

    override init() {
        super.init()
        loadPersistedDecisions()
        authorizationStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        PHPhotoLibrary.shared().register(self)
        if authorizationStatus == .authorized || authorizationStatus == .limited {
            loadAssets()
        }
    }

    deinit {
        PHPhotoLibrary.shared().unregisterChangeObserver(self)
    }

    // MARK: - Counts & Stats

    var keptCount: Int {
        decisions.values.filter { $0 == .keep }.count
    }

    var laterCount: Int {
        decisions.values.filter { $0 == .later }.count
    }

    var trashCount: Int {
        decisions.values.filter { $0 == .delete }.count
    }

    var unreviewedCount: Int {
        allAssets.filter { decisions[$0.id] == nil }.count
    }

    var trashedAssets: [PhotoAssetInfo] {
        allAssets.filter { decisions[$0.id] == .delete }
    }

    var canUndo: Bool {
        !undoStack.isEmpty
    }

    // MARK: - Authorization

    func requestAuthorizationIfNeeded() {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        authorizationStatus = current

        switch current {
        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] newStatus in
                Task { @MainActor in
                    guard let self else { return }
                    self.authorizationStatus = newStatus
                    if newStatus == .authorized || newStatus == .limited {
                        self.loadAssets()
                    }
                }
            }
        case .authorized, .limited:
            if allAssets.isEmpty {
                loadAssets()
            }
        default:
            break
        }
    }

    // MARK: - Fetching & Deck Management

    func loadAssets() {
        guard authorizationStatus == .authorized || authorizationStatus == .limited else { return }
        isLoading = true

        let newestFirst = sortNewestFirst
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: !newestFirst)]
            options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)

            let result = PHAsset.fetchAssets(with: options)
            var fetched: [PhotoAssetInfo] = []
            fetched.reserveCapacity(result.count)
            result.enumerateObjects { asset, _, _ in
                fetched.append(PhotoAssetInfo(asset: asset))
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.allAssets = fetched
                self.pruneMissingAssetDecisions()
                self.rebuildDeck()
                self.isLoading = false
            }
        }
    }

    func rebuildDeck() {
        let filtered: [PhotoAssetInfo]
        switch activeFilter {
        case .unreviewed:
            filtered = allAssets.filter { decisions[$0.id] == nil }
        case .later:
            filtered = allAssets.filter { decisions[$0.id] == .later }
        case .screenshots:
            filtered = allAssets.filter { $0.isScreenshot && decisions[$0.id] != .delete }
        case .all:
            filtered = allAssets.filter { decisions[$0.id] != .delete }
        }

        currentDeck = filtered
        updateCachingWindow()
    }

    // MARK: - Swiping & Undo

    func applyDecision(_ decision: SwipeDecision, to item: PhotoAssetInfo) {
        guard let index = currentDeck.firstIndex(of: item) else { return }

        let previous = decisions[item.id]
        decisions[item.id] = decision
        savePersistedDecisions()

        undoStack.append(
            SwipeHistoryEntry(
                assetID: item.id,
                previousDecision: previous,
                newDecision: decision,
                previousIndex: index
            )
        )
        if undoStack.count > 100 {
            undoStack.removeFirst(undoStack.count - 100)
        }

        currentDeck.remove(at: index)

        // When reviewing the "Decide Later" bucket and swiping up again,
        // push the card to the end of the queue if other cards remain.
        if activeFilter == .later && decision == .later && !currentDeck.isEmpty {
            currentDeck.append(item)
        }

        updateCachingWindow()
    }

    func undoLastSwipe() {
        guard let entry = undoStack.popLast() else { return }

        if let previous = entry.previousDecision {
            decisions[entry.assetID] = previous
        } else {
            decisions.removeValue(forKey: entry.assetID)
        }
        savePersistedDecisions()

        if let item = allAssets.first(where: { $0.id == entry.assetID }) {
            // Remove if it was cycled to the back (e.g. Decide Later loop)
            currentDeck.removeAll { $0.id == item.id }
            let targetIndex = min(entry.previousIndex, currentDeck.count)
            currentDeck.insert(item, at: targetIndex)
        }

        updateCachingWindow()
    }

    func restoreFromTrash(_ item: PhotoAssetInfo, as decision: SwipeDecision = .later) {
        decisions[item.id] = decision
        savePersistedDecisions()
        rebuildDeck()
    }

    func clearSavedDecisions(keepingTrash: Bool = true) {
        if keepingTrash {
            decisions = decisions.filter { $0.value == .delete }
        } else {
            decisions.removeAll()
        }
        undoStack.removeAll()
        savePersistedDecisions()
        rebuildDeck()
    }

    // MARK: - Batch Delete via Photos

    func commitTrash() async {
        let trashIDs = decisions.compactMap { $0.value == .delete ? $0.key : nil }
        guard !trashIDs.isEmpty else { return }

        isDeletingTrash = true
        defer { isDeletingTrash = false }

        let fetchResult = PHAsset.fetchAssets(withLocalIdentifiers: trashIDs, options: nil)
        var assetsToDelete: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            assetsToDelete.append(asset)
        }

        guard !assetsToDelete.isEmpty else {
            for id in trashIDs { decisions.removeValue(forKey: id) }
            savePersistedDecisions()
            rebuildDeck()
            return
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assetsToDelete as NSFastEnumeration)
            }
            for id in trashIDs {
                decisions.removeValue(forKey: id)
            }
            undoStack.removeAll { trashIDs.contains($0.assetID) }
            savePersistedDecisions()
            loadAssets()
        } catch let error as NSError {
            // User tapping "Don't Allow" on the system confirmation throws PHPhotosError.userCancelled (3072)
            if !(error.domain == PHPhotosErrorDomain && error.code == PHPhotosError.userCancelled.rawValue) {
                errorMessage = "Could not delete photos: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Image Loading & Preheating

    @discardableResult
    func requestCardImage(
        for asset: PHAsset,
        targetSize: CGSize? = nil,
        completion: @escaping (UIImage?) -> Void
    ) -> PHImageRequestID {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true

        return cachingManager.requestImage(
            for: asset,
            targetSize: targetSize ?? cardTargetSize,
            contentMode: .aspectFit,
            options: options
        ) { image, _ in
            DispatchQueue.main.async {
                completion(image)
            }
        }
    }

    @discardableResult
    func requestThumbnail(
        for asset: PHAsset,
        size: CGSize = CGSize(width: 300, height: 300),
        completion: @escaping (UIImage?) -> Void
    ) -> PHImageRequestID {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true

        return cachingManager.requestImage(
            for: asset,
            targetSize: size,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            DispatchQueue.main.async {
                completion(image)
            }
        }
    }

    @discardableResult
    func requestFullResolutionImage(
        for asset: PHAsset,
        completion: @escaping (UIImage?) -> Void
    ) -> PHImageRequestID {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true

        return PHImageManager.default().requestImage(
            for: asset,
            targetSize: PHImageManagerMaximumSize,
            contentMode: .aspectFit,
            options: options
        ) { image, _ in
            DispatchQueue.main.async {
                completion(image)
            }
        }
    }

    func cancelImageRequest(_ requestID: PHImageRequestID) {
        cachingManager.cancelImageRequest(requestID)
    }

    private func updateCachingWindow() {
        let upcoming = Array(currentDeck.prefix(5)).map(\.asset)
        let upcomingIDs = Set(upcoming.map(\.localIdentifier))

        guard upcomingIDs != cachedAssetIDs else { return }
        cachedAssetIDs = upcomingIDs

        cachingManager.stopCachingImagesForAllAssets()
        guard !upcoming.isEmpty else { return }

        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true

        cachingManager.startCachingImages(
            for: upcoming,
            targetSize: cardTargetSize,
            contentMode: .aspectFit,
            options: options
        )
    }

    // MARK: - PHPhotoLibraryChangeObserver

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.authorizationStatus == .authorized || self.authorizationStatus == .limited {
                self.loadAssets()
            }
        }
    }

    // MARK: - Persistence

    private func loadPersistedDecisions() {
        guard let data = try? Data(contentsOf: decisionsFileURL),
              let decoded = try? JSONDecoder().decode([String: SwipeDecision].self, from: data) else {
            return
        }
        decisions = decoded
    }

    private func savePersistedDecisions() {
        guard let data = try? JSONEncoder().encode(decisions) else { return }
        try? data.write(to: decisionsFileURL, options: [.atomic])
    }

    private func pruneMissingAssetDecisions() {
        let validIDs = Set(allAssets.map(\.id))
        let pruned = decisions.filter { validIDs.contains($0.key) }
        if pruned.count != decisions.count {
            decisions = pruned
            savePersistedDecisions()
        }
    }
}
