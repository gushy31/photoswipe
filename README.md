# PhotoSwipe

A Tinder-style iOS photo sorter built in SwiftUI (`iOS 16+`) designed for **SideStore** and **LiveContainer**.

## Gestures
- **Swipe Left**: Queue photo for deletion (Trash Queue)
- **Swipe Right**: Keep photo
- **Swipe Up**: Decide Later (moves to the `Decide Later` deck)
- **Tap photo**: Full-screen pinch-to-zoom inspector
- **Undo button**: Reverses your last swipe

## Safe Deletion Flow
Swiping left adds photos to an in-app **Trash Queue** instead of interrupting every swipe with an iOS system prompt. When you're ready, tap the red **Trash** pill at the top to review thumbnails, rescue any mistakes, and tap **Delete Photos from iPhone** once (iOS asks once and moves them to *Recently Deleted* for 30 days).

## Building the `.ipa` for SideStore / LiveContainer

### Option 1: GitHub Actions (No Xcode needed on your Mac)
1. Push this folder to a GitHub repository.
2. Open the **Actions** tab and run **Build Unsigned IPA** (or push to `main`).
3. Download the `PhotoSwipe-ipa` artifact containing `PhotoSwipe.ipa`.

### Option 2: On a Mac with Xcode installed
```bash
chmod +x build_ipa.sh
./build_ipa.sh
```
This outputs an unsigned `PhotoSwipe.ipa` in the project root.

## Installing on iPhone
1. Send `PhotoSwipe.ipa` to your iPhone (AirDrop, iCloud Drive, or Files).
2. **LiveContainer**: Open LiveContainer → `+` → Import `PhotoSwipe.ipa` (uses zero extra SideStore App IDs).
3. **SideStore** (standalone): Open SideStore → My Apps → `+` → select `PhotoSwipe.ipa`.
4. When prompted (or in iOS Settings → **LiveContainer** / **PhotoSwipe** → **Photos**), grant **Full Access** so it can load and delete photos.
