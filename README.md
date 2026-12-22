# Kalingo

One Igbo phrase a day, and a weaverbird that grows with you. Works offline, with no account.

![Kalingo on three phones](marketing/banner.png)

Open `Kalingo.swiftpm` in Xcode and run it. iOS 16 or later.

## Where things are

| Folder | What it holds |
|---|---|
| `content/igbo_phrases.csv` | The phrases. Edit these here. |
| `tools/content.py` | Checks the CSV and writes the app's JSON |
| `Kalingo.swiftpm/Core` | Rules: daily phrase, streaks, review, reminders, pronunciation |
| `Kalingo.swiftpm/Bird` | The bird, its home and the app icon |
| `Kalingo.swiftpm/Features` | Screens |
| `tools/CoreTests` | Tests and the pronunciation benchmark |
| `marketing` | App Store images, screenshots and listing text |
| `docs` | Content questions, pronunciation findings, screenshots |

## Common tasks

Change content: edit the CSV, then run `python3 tools/content.py build`.

Run the tests: `cd tools/CoreTests && swift test`. If that can't find XCTest, put `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` in front.

Replace a drawn part with finished art: add an image named like `bird-chick-wing` to Assets (see `Bird/BirdLook.swift`).

Try later stages in a debug build with launch arguments: `-demoLearned 25 -demoHour 19 -demoTab learn`, `-demoDays 1`, or `-demoReset YES` to start over. `-demoLearned` and `-demoReset` replace saved progress.

## Checklist

- [x] Phrases, recordings and IDs preserved and checked
- [x] Onboarding, daily lesson, hatching, home, learning path, practice, profile
- [x] Streaks, XP, levels, achievements, accessories, spaced review
- [x] Local reminders that open the lesson
- [x] On-device pronunciation comparison, with benchmark
- [x] Light and dark, large text, Reduce Motion, small iPhone, iPad
- [ ] Native-speaker review of `docs/content-review.md`
- [ ] Pronunciation test with real speakers
- [ ] Test on a physical iPhone and on iOS 16
