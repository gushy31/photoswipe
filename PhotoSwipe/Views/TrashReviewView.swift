import Photos
import SwiftUI
import UIKit

struct TrashReviewView: View {
    @EnvironmentObject private var library: PhotoLibraryManager
    @Environment(\.dismiss) private var dismiss

    private let columns = [
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if library.trashedAssets.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "trash.slash")
                            .font(.system(size: 46))
                            .foregroundStyle(.secondary)
                        Text("Trash Queue is Empty")
                            .font(.headline)
                        Text("Photos you swipe left on appear here so you can double-check them before deleting from your iPhone.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Tap any photo to rescue it back to Keep or Decide Later.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)

                            LazyVGrid(columns: columns, spacing: 4) {
                                ForEach(library.trashedAssets) { item in
                                    TrashThumbnailCell(item: item)
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                        .padding(.top, 8)
                    }
                }
            }
            .navigationTitle("Trash Queue (\(library.trashCount))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                if !library.trashedAssets.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Rescue All to Decide Later") {
                                for item in library.trashedAssets {
                                    library.restoreFromTrash(item, as: .later)
                                }
                            }
                            Button("Rescue All as Keep") {
                                for item in library.trashedAssets {
                                    library.restoreFromTrash(item, as: .keep)
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !library.trashedAssets.isEmpty {
                    VStack(spacing: 8) {
                        Button {
                            Task {
                                await library.commitTrash()
                                if library.trashedAssets.isEmpty {
                                    dismiss()
                                }
                            }
                        } label: {
                            HStack {
                                if library.isDeletingTrash {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Image(systemName: "trash.fill")
                                }
                                Text("Delete \(library.trashCount) Photo\(library.trashCount == 1 ? "" : "s") from iPhone")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .disabled(library.isDeletingTrash)

                        Text("iOS will ask once to confirm moving them to Recently Deleted.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .background(.ultraThinMaterial)
                }
            }
        }
    }
}

private struct TrashThumbnailCell: View {
    let item: PhotoAssetInfo
    @EnvironmentObject private var library: PhotoLibraryManager
    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID

    var body: some View {
        Menu {
            Button {
                library.restoreFromTrash(item, as: .keep)
            } label: {
                Label("Rescue to Keep", systemImage: "checkmark.circle")
            }
            Button {
                library.restoreFromTrash(item, as: .later)
            } label: {
                Label("Move to Decide Later", systemImage: "clock.arrow.circlepath")
            }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Color(white: 0.14)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let image {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            ProgressView()
                                .scaleEffect(0.75)
                        }
                    }
                    .clipped()

                Image(systemName: "arrow.uturn.left.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .shadow(radius: 2)
                    .padding(6)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .onAppear {
            requestID = library.requestThumbnail(for: item.asset) { img in
                if let img {
                    self.image = img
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
