import Photos
import PhotosUI
import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var library: PhotoLibraryManager

    @State private var programmaticDecision: SwipeDecision?
    @State private var inspectedItem: PhotoAssetInfo?
    @State private var showTrashSheet = false
    @State private var showOptionsSheet = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch library.authorizationStatus {
            case .notDetermined:
                onboardingPermissionView
            case .denied, .restricted:
                deniedPermissionView
            case .authorized, .limited:
                mainSorterView
            @unknown default:
                onboardingPermissionView
            }
        }
        .onAppear {
            if library.authorizationStatus == .authorized || library.authorizationStatus == .limited {
                library.requestAuthorizationIfNeeded()
            }
        }
        .sheet(item: $inspectedItem) { item in
            PhotoDetailSheet(item: item) { decision in
                programmaticDecision = decision
            }
        }
        .sheet(isPresented: $showTrashSheet) {
            TrashReviewView()
        }
        .sheet(isPresented: $showOptionsSheet) {
            StatsAndFilterSheet()
        }
        .alert("Error", isPresented: Binding(
            get: { library.errorMessage != nil },
            set: { if !$0 { library.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { library.errorMessage = nil }
        } message: {
            Text(library.errorMessage ?? "")
        }
    }

    // MARK: - Main Sorter UI

    private var mainSorterView: some View {
        VStack(spacing: 14) {
            topBar

            if library.authorizationStatus == .limited {
                limitedAccessBanner
            }

            ZStack {
                if library.isLoading && library.currentDeck.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(.white)
                        Text("Loading your photos…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else if library.currentDeck.isEmpty {
                    emptyDeckView
                } else {
                    cardStack
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)

            actionBar
                .padding(.bottom, 10)
        }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(PhotoBucketFilter.allCases) { filter in
                    Button {
                        library.activeFilter = filter
                    } label: {
                        Label(
                            filter.rawValue,
                            systemImage: library.activeFilter == filter ? "checkmark" : filter.systemImage
                        )
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: library.activeFilter.systemImage)
                    Text(library.activeFilter.rawValue)
                        .fontWeight(.semibold)
                    Text("(\(library.currentDeck.count))")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                }
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(white: 0.14), in: Capsule())
            }

            Spacer()

            Button {
                showTrashSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "trash.fill")
                    Text("\(library.trashCount)")
                        .fontWeight(.bold)
                        .monospacedDigit()
                }
                .font(.subheadline)
                .foregroundStyle(library.trashCount > 0 ? .white : .secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    library.trashCount > 0 ? Color.red.opacity(0.85) : Color(white: 0.14),
                    in: Capsule()
                )
            }

            Button {
                showOptionsSheet = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(9)
                    .background(Color(white: 0.14), in: Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var limitedAccessBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "photo.badge.plus")
                .foregroundStyle(.orange)
            Text("Limited photo access is enabled.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Select More") {
                presentLimitedLibraryPicker()
            }
            .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 16)
    }

    private var cardStack: some View {
        let visibleCards = Array(library.currentDeck.prefix(3))
        return ZStack {
            ForEach(Array(visibleCards.enumerated().reversed()), id: \.element.id) { index, item in
                SwipeCardView(
                    item: item,
                    isTopCard: index == 0,
                    stackIndex: index,
                    programmaticDecision: index == 0 ? $programmaticDecision : .constant(nil),
                    onSwiped: { decision in
                        library.applyDecision(decision, to: item)
                    },
                    onTapInspect: {
                        inspectedItem = item
                    }
                )
                .zIndex(Double(visibleCards.count - index))
            }
        }
    }

    private var actionBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 20) {
                ActionCircleButton(
                    systemImage: "trash.fill",
                    color: .red,
                    size: 58,
                    disabled: library.currentDeck.isEmpty
                ) {
                    programmaticDecision = .delete
                }

                ActionCircleButton(
                    systemImage: "arrow.uturn.backward",
                    color: .gray,
                    size: 46,
                    disabled: !library.canUndo
                ) {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    library.undoLastSwipe()
                }

                ActionCircleButton(
                    systemImage: "arrow.up",
                    color: .orange,
                    size: 54,
                    disabled: library.currentDeck.isEmpty
                ) {
                    programmaticDecision = .later
                }

                ActionCircleButton(
                    systemImage: "checkmark",
                    color: .green,
                    size: 58,
                    disabled: library.currentDeck.isEmpty
                ) {
                    programmaticDecision = .keep
                }
            }

            HStack(spacing: 18) {
                Text("← Delete")
                    .foregroundStyle(.red.opacity(0.85))
                Text("↑ Decide Later")
                    .foregroundStyle(.orange.opacity(0.85))
                Text("Keep →")
                    .foregroundStyle(.green.opacity(0.85))
            }
            .font(.caption2.weight(.semibold))
        }
    }

    private var emptyDeckView: some View {
        VStack(spacing: 18) {
            Image(systemName: "sparkles")
                .font(.system(size: 52))
                .foregroundStyle(.green)

            Text("All Caught Up!")
                .font(.title2.bold())

            Text("No photos left in \"\(library.activeFilter.rawValue)\".")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(spacing: 10) {
                if library.trashCount > 0 {
                    Button {
                        showTrashSheet = true
                    } label: {
                        Label("Review & Delete \(library.trashCount) Photo\(library.trashCount == 1 ? "" : "s")", systemImage: "trash.fill")
                            .frame(maxWidth: 260)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }

                if library.laterCount > 0 && library.activeFilter != .later {
                    Button {
                        library.activeFilter = .later
                    } label: {
                        Label("Review \(library.laterCount) Decide Later", systemImage: "clock.arrow.circlepath")
                            .frame(maxWidth: 260)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }

                Button {
                    showOptionsSheet = true
                } label: {
                    Text("Sorting Options")
                        .frame(maxWidth: 260)
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 4)
        }
        .padding()
    }

    // MARK: - Permission Views

    private var onboardingPermissionView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "photo.stack.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)

            VStack(spacing: 8) {
                Text("PhotoSwipe")
                    .font(.largeTitle.bold())
                Text("Sort your camera roll fast with simple swipes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 14) {
                GestureGuideRow(icon: "arrow.left.circle.fill", color: .red, title: "Swipe Left", subtitle: "Send photo to Trash Queue")
                GestureGuideRow(icon: "arrow.right.circle.fill", color: .green, title: "Swipe Right", subtitle: "Keep photo in library")
                GestureGuideRow(icon: "arrow.up.circle.fill", color: .orange, title: "Swipe Up", subtitle: "Save for Decide Later")
            }
            .padding(20)
            .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal, 24)

            Spacer()

            Button {
                library.requestAuthorizationIfNeeded()
            } label: {
                Text("Allow Photo Library Access")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private var deniedPermissionView: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.shield")
                .font(.system(size: 56))
                .foregroundStyle(.orange)

            Text("Photo Access Required")
                .font(.title2.bold())

            Text("Allow PhotoSwipe (or LiveContainer, if running inside LiveContainer) to access your Photos in iOS Settings so you can sort and delete pictures.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("Open iOS Settings")
                    .fontWeight(.semibold)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func presentLimitedLibraryPicker() {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController else {
            return
        }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: root)
    }
}

private struct ActionCircleButton: View {
    let systemImage: String
    let color: Color
    let size: CGFloat
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(disabled ? .gray : color)
                .frame(width: size, height: size)
                .background(Color(white: 0.14), in: Circle())
                .overlay(
                    Circle()
                        .strokeBorder(disabled ? Color.white.opacity(0.08) : color.opacity(0.45), lineWidth: 1.5)
                )
        }
        .disabled(disabled)
    }
}

private struct GestureGuideRow: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
