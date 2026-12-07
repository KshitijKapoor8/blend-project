# Presentation seed and simulator preview

This branch creates a separate local presentation environment. It does not deploy rules, use a real Firebase project, or add any paid API. The branch also corrects Profile’s existing fixed “Your taste” sample values to use actual saved rating averages. No merge is needed to run the preview.

Only these four accounts are present:

| Name | Email | Distinct cafés rated |
|---|---|---:|
| Kshitij | kshitij@blend.test | 31 |
| Karnika | karnika@blend.test | 24 |
| Aarav (presenter, shown as You) | aarav@blend.test | 21 |
| Pranav | pranav@blend.test | 18 |

Password for every local account: `BlendDemo123!`. These credentials exist only in the local Auth emulator. There are no Demo suffixes or older placeholder profiles in this dataset.

## What is populated

- 94 distinct user/café ratings across 40 MapKit cafés in central, north, south, and east Austin.
- Default review scores range from 1.7 to 4.9. Five-category ratings are varied and contain meaningful tradeoffs, with 94 distinct written reviews.
- Reviews span roughly three months, with four recent posts to start the Feed. Revisited cafés have visit counts greater than one without inflating the leaderboard.
- 6 accepted friendships connect all four people, 131 seeded likes, and 46 comments.
- Complete profile bios, usernames and username claims; 4 fictional opt-in approximate Nearby locations.
- All 40 community summaries are calculated from the same counted ratings. Personal review scores use `BlendScore`'s default category weights, not each person's personal survey.
- Different saved 5%-step preferences for each user. Aarav shares 15 rated cafés with Kshitij, 16 with Karnika, and 10 with Pranav. Other cafés exercise estimated Blend fits.

Café identities, addresses and coordinates were captured from MapKit. The script uses the same identifier sanitization as `CafeIdentity`, so opening these cafés from Discover can find their seeded ratings. Apple may change place identities later; this is a captured fixture, not a live business directory. `export-cafes.swift` can capture a new pool if needed.

All reviews, ratings, biographies, visits, likes, comments and user locations are fictional presentation data. They are not actual customer reviews or factual claims about the businesses. No invented opening hours or fake café photographs are supplied.

## Start, seed, and verify

Requires Node.js 20+, Java 21+, and Xcode with an installed iOS simulator runtime. The current preview was verified with Xcode 26.0.1 and iOS 26.0.1.

From this directory:

```sh
npm install
npm start
```

Leave that terminal running. In another terminal in this directory:

```sh
npm run check
npm run seed
npm run verify
npm run snapshot
```

The scripts refuse production project/environment overrides and use only:

- Project: `demo-blend-showcase`
- Auth: `127.0.0.1:9198`
- Firestore: `127.0.0.1:8288`

`seed` replaces this dedicated local project's Firestore contents, including comment threads. Re-running it produces the same counts and café/user relationships, with dates refreshed relative to now. Auth account IDs are reused. It never targets the older `demo-blend-preview` fixture or the real Firebase project.

`verify` checks authenticated reads for all users, exact distinct counts, friendships, community summaries, Nearby membership, preference reads, like/unlike and post/delete round trips, and denial of unrelated-user reads. Temporary interaction checks restore their starting state. `accounts.json` and `verification.json` are generated locally and ignored by Git.

To restore a saved rehearsal after stopping the emulators:

```sh
npm run restore
```

Nearby locations expire for Blend after 24 hours, and review dates will age. Before the presentation, restart the emulators and run `npm run seed` and `npm run verify` again, then relaunch the app. Export a fresh snapshot afterward if desired. Do not seed while somebody is using the preview.

## Separate simulator app

Generate a new preview directory outside the repository:

```sh
python3 prepare-preview.py /tmp/blend-showcase --xcode-26-0
```

Omit `--xcode-26-0` with an Xcode version that supports the repository's iOS/Firebase requirements. The compatibility flag changes only the generated copy: iOS 26.0, Firebase 12.6, and an explicit nonisolated deinitializer for the preferences service to avoid the older simulator runtime crash documented in [swiftlang/swift#88036](https://github.com/swiftlang/swift/issues/88036).

Open `/tmp/blend-showcase/blend-project.xcodeproj` in Xcode, choose the `blend-project` scheme and an iOS simulator, and Run. The generated app uses bundle ID `com.iosclass.blend-preview`, dummy Firebase options, local emulator endpoints and automatic sign-in as Aarav. It warms the real friend/rating/location cache before opening Feed. It contains no production Firebase configuration.

This is a simulator configuration: loopback refers to this Mac. Physical devices would require a separately configured network connection. Discover and the native Apple place sheet require an internet connection. No Google Places, paid routing API, Cloud Functions, billing activation, or remote photo service is used. Distances use the existing local straight-line calculation.

`preview/ShowcaseScreens.swift` is an optional hosted XCTest walkthrough for a test target attached to the generated local preview. It uses actual seeded services, not fake UI models, and captures Feed, leaderboard, profile, full review, friend picker, Blend, preferences, comments, friend profile and café detail. It is not compiled into the app.

## Suggested rehearsal

1. Feed: Kshitij's Proud Mary review, Karnika's Flitch review, a like, and a comment.
2. Ranks: show 31 / 24 / 21 / 18; open Kshitij's profile and browse the ratings.
3. Profile: open one of Aarav's saved ratings to show all category scores and the complete note.
4. Blend: select Karnika. The seeded result is calculated by the actual algorithm: 89% taste match from 16 shared cafés. Figure 8 and Flitch have different per-person fits and distances.
5. Preferences: adjust the 5% controls, save, and recreate the Blend to show the effect. Reseed afterward to restore the starting preferences.
6. Discover: search a seeded café such as Proud Mary Coffee on South Lamar. Its café detail shows all four community ratings alongside your own rating. Log another visit to demonstrate that repeat visits do not count as additional distinct cafés.

All changes stay on `demo-realistic-cafe-data` until explicitly approved for merging.

## Profile consistency correction

The existing Profile storyboard contained fixed sample averages (including Atmosphere 4.6 and Product 4.5). The controller now replaces that sample card with the shared rating summary component, calculated from the signed-in user’s saved category ratings. Blanks are excluded from category counts, invalid ratings are skipped, and empty/error states show a message. Deleting a rating triggers the existing reload and recalculates the card. The hosted walkthrough checks Aarav’s actual seeded averages: Coffee & drinks 3.7 and Atmosphere 3.9.

## Revisit regression verification

For the hosted `Tests/RevisitPersistenceViewTests.swift` check, run `node prepare-revisit-regression.mjs` after seeding. It creates three clearly scoped temporary ratings for the local Aarav account. The test exercises the actual Rate screen against those records: legacy first-post edits, legacy revisit edits, repeated edits, revisit counts and community totals. It skips outside the local showcase configuration. Run `node prepare-revisit-regression.mjs --cleanup` afterward, then `npm run verify` to confirm the original 94-rating presentation fixture is intact.
