import Photos
import SwiftUI
import UIKit

struct PhotoDetailSheet: View {
    let item: PhotoAssetInfo
    let onDecision: (SwipeDecision) -> Void

    @EnvironmentObject private var library: PhotoLibraryManager
    @Environment(\.dismiss) private var dismiss

    @State private var fullImage: UIImage?
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if let fullImage {
                    Image(uiImage: fullImage)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(scale)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { value in
                                    scale = min(max(1.0, lastScale * value), 5.0)
                                }
                                .onEnded { _ in
                                    lastScale = scale
                                }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                if scale > 1.2 {
                                    scale = 1.0
                                    lastScale = 1.0
                                } else {
                                    scale = 2.5
                                    lastScale = 2.5
                                }
                            }
                        }
                } else {
                    ProgressView()
                        .tint(.white)
                }
            }
            .navigationTitle(item.creationDateText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Text(item.resolutionText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 16) {
                    Button {
                        dismiss()
                        onDecision(.delete)
                    } label: {
                        Label("Delete", systemImage: "trash.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)

                    Button {
                        dismiss()
                        onDecision(.later)
                    } label: {
                        Label("Later", systemImage: "clock.arrow.circlepath")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)

                    Button {
                        dismiss()
                        onDecision(.keep)
                    } label: {
                        Label("Keep", systemImage: "checkmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
                .padding()
                .background(.ultraThinMaterial)
            }
        }
        .onAppear {
            requestID = library.requestFullResolutionImage(for: item.asset) { image in
                if let image {
                    self.fullImage = image
                }
            }
        }
        .onDisappear {
            if requestID != PHInvalidImageRequestID {
                library.cancelImageRequest(requestID)
            }
        }
    }
}
