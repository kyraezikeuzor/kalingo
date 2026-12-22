# Marketing images

| Folder | Use it for |
|---|---|
| `app-store/iphone` | App Store screenshots for the 6.9-inch iPhone, 1320 × 2868 |
| `app-store/ipad` | App Store screenshots for the 13-inch iPad, 2064 × 2752 |
| `screens` | Plain full-size screenshots |
| `framed` | Phones on a transparent background, for posts and slides |
| `banner.png` | Page headers |
| `app-icon.png` | The app icon, 1024 × 1024 |

Upload the App Store sets in number order. `app-store-listing.md` has the text to go with them.

The screenshots show demo progress. The speaking result uses a slowed copy of the lesson recording as the learner's voice.

## Making them again

1. Replace the pictures in `screens` with new simulator screenshots of the same names and sizes (iPhone 17 Pro Max and iPad Pro 13-inch).
2. Run a debug build in the simulator with `-demoStore /full/path/to/marketing`.

Headlines and scenes are in `Kalingo.swiftpm/Bird/StoreArt.swift`.
