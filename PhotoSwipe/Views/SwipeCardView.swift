import Photos
import SwiftUI
import UIKit

struct SwipeCardView: View {
    let item: PhotoAssetInfo
    let isTopCard: Bool
    let stackIndex: Int
    @Binding var programmaticDecision: SwipeDecision?
    let onSwiped: (SwipeDecision) -> Void
    let onTapInspect: () -> Void

    @EnvironmentObject private var library: PhotoLibraryManager

    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID
    @State private var dragOffset: CGSize = .zero
    @State private var activeZone: SwipeDecision?
    @State private var isDismissing = false

    private let horizontalThreshold: CGFloat = 105
    private let verticalThreshold: CGFloat = 95

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color(white: 0.11))

                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: geo.size.width, maxHeight: geo.size.height)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                } else {
                    VStack(spacing: 12) {
                        ProgressView()
                            .tint(.white.opacity(0.7))
                        Text("Loading photo…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                // Bottom metadata scrim
                VStack {
                    Spacer()
                    metadataFooter
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                // Tinder-style directional stamps
                if isTopCard {
                    stampOverlays
                        .padding(24)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isTopCard && activeZone != nil ? 3 : 1)
            )
            .shadow(color: .black.opacity(0.45), radius: 16, x: 0, y: 10)
            .offset(x: isTopCard ? dragOffset.width : 0, y: isTopCard ? dragOffset.height : CGFloat(stackIndex) * 10)
            .scaleEffect(isTopCard ? 1.0 : max(0.88, 1.0 - CGFloat(stackIndex) * 0.045))
            .rotationEffect(.degrees(isTopCard ? Double(dragOffset.width / 20.0) : 0))
            .opacity(isTopCard ? cardOpacity : max(0.4, 1.0 - Double(stackIndex) * 0.25))
            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: stackIndex)
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .onTapGesture {
                guard isTopCard, !isDismissing else { return }
                onTapInspect()
            }
            .gesture(isTopCard ? dragGesture(containerSize: geo.size) : nil)
            .onChange(of: programmaticDecision) { newDecision in
                guard isTopCard, let decision = newDecision, !isDismissing else { return }
                programmaticDecision = nil
                commitSwipe(decision, containerSize: geo.size)
            }
        }
        .onAppear(perform: loadImage)
        .onDisappear(perform: cancelLoad)
    }

    // MARK: - Subviews

    private var metadataFooter: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !item.badges.isEmpty {
                HStack(spacing: 6) {
                    ForEach(item.badges, id: \.self) { badge in
                        Text(badge.uppercased())
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.ultraThinMaterial, in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
            }

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.creationDateText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(item.resolutionText)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                }
                Spacer()
                if isTopCard {
                    Label("Tap to zoom", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.35), in: Capsule())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .padding(.top, 44)
        .background(
            LinearGradient(
                colors: [.clear, .black.opacity(0.72), .black.opacity(0.88)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var stampOverlays: some View {
        ZStack {
            // KEEP (Swipe Right)
            VStack {
                HStack {
                    StampBadge(title: "KEEP", systemImage: "checkmark", color: .green)
                        .rotationEffect(.degrees(-14))
                        .opacity(keepProgress)
                    Spacer()
                }
                Spacer()
            }

            // DELETE (Swipe Left)
            VStack {
                HStack {
                    Spacer()
                    StampBadge(title: "DELETE", systemImage: "trash.fill", color: .red)
                        .rotationEffect(.degrees(14))
                        .opacity(deleteProgress)
                }
                Spacer()
            }

            // DECIDE LATER (Swipe Up)
            VStack {
                Spacer()
                StampBadge(title: "DECIDE LATER", systemImage: "clock.arrow.circlepath", color: .orange)
                    .opacity(laterProgress)
                    .padding(.bottom, 64)
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Drag Progress & Styling

    private var keepProgress: Double {
        guard dragOffset.width > 12, !isUpDominant else { return 0 }
        return min(1.0, Double((dragOffset.width - 12) / horizontalThreshold))
    }

    private var deleteProgress: Double {
        guard dragOffset.width < -12, !isUpDominant else { return 0 }
        return min(1.0, Double((-dragOffset.width - 12) / horizontalThreshold))
    }

    private var laterProgress: Double {
        guard dragOffset.height < -15, isUpDominant else { return 0 }
        return min(1.0, Double((-dragOffset.height - 15) / verticalThreshold))
    }

    private var isUpDominant: Bool {
        dragOffset.height < -20 && abs(dragOffset.height) > abs(dragOffset.width) * 1.05
    }

    private var borderColor: Color {
        switch activeZone {
        case .keep: return .green.opacity(0.85)
        case .delete: return .red.opacity(0.85)
        case .later: return .orange.opacity(0.85)
        case nil: return .white.opacity(0.12)
        }
    }

    private var cardOpacity: Double {
        let maxDist = max(abs(dragOffset.width), abs(dragOffset.height))
        if maxDist < 220 { return 1.0 }
        return max(0.0, 1.0 - Double(maxDist - 220) / 260.0)
    }

    // MARK: - Gesture

    private func dragGesture(containerSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                guard !isDismissing else { return }
                dragOffset = value.translation
                let zone = resolvedZone(for: value.translation)
                if zone != activeZone {
                    activeZone = zone
                    if zone != nil {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                }
            }
            .onEnded { value in
                guard !isDismissing else { return }
                let decision = resolvedZone(for: value.translation)
                    ?? resolvedZone(for: value.predictedEndTranslation, multiplier: 0.65)

                if let decision {
                    commitSwipe(decision, containerSize: containerSize)
                } else {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                        dragOffset = .zero
                        activeZone = nil
                    }
                }
            }
    }

    private func resolvedZone(for translation: CGSize, multiplier: CGFloat = 1.0) -> SwipeDecision? {
        let dx = translation.width * multiplier
        let dy = translation.height * multiplier

        if dy < -verticalThreshold && abs(dy) > abs(dx) * 1.05 {
            return .later
        }
        if dx < -horizontalThreshold {
            return .delete
        }
        if dx > horizontalThreshold {
            return .keep
        }
        return nil
    }

    private func commitSwipe(_ decision: SwipeDecision, containerSize: CGSize) {
        isDismissing = true
        activeZone = decision

        let feedbackStyle: UIImpactFeedbackGenerator.FeedbackStyle = decision == .delete ? .medium : .soft
        UIImpactFeedbackGenerator(style: feedbackStyle).impactOccurred()

        let exitOffset: CGSize
        switch decision {
        case .keep:
            exitOffset = CGSize(width: containerSize.width + 260, height: dragOffset.height + 40)
        case .delete:
            exitOffset = CGSize(width: -(containerSize.width + 260), height: dragOffset.height + 40)
        case .later:
            exitOffset = CGSize(width: dragOffset.width * 0.4, height: -(containerSize.height + 260))
        }

        withAnimation(.easeOut(duration: 0.22)) {
            dragOffset = exitOffset
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            onSwiped(decision)
        }
    }

    // MARK: - Image Loading

    private func loadImage() {
        cancelLoad()
        requestID = library.requestCardImage(for: item.asset) { fetched in
            if let fetched {
                self.image = fetched
            }
        }
    }

    private func cancelLoad() {
        if requestID != PHInvalidImageRequestID {
            library.cancelImageRequest(requestID)
            requestID = PHInvalidImageRequestID
        }
    }
}

private struct StampBadge: View {
    let title: String
    let systemImage: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
            Text(title)
        }
        .font(.system(size: 22, weight: .heavy, design: .rounded))
        .foregroundStyle(color)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(color, lineWidth: 3)
        )
    }
}
