# Blend

## Contributions

| Team Member | Contributions |
|---|---|
| **Karnika Choudhury (25%)** | • Fixed bugs left over from the Alpha release<br>• Tested code from others heavily  |
| **Kshitij Kapoor (25%)** | • Added features to map page functionality<br>• Added the ability to view a coffee's page from the discover page |
| **Aarnawa Koirala (25%)** | • Created the Feed page & functionality |
| **Pranav Tonpe (25%)** | • Created the Friends and Map pages & functionality |


## Alpha Deviations

- **Discover radius:** The Discover page should use the radius stored in the user's profile. This is a minor fix planned for the next release.
- **Ratings:** For now, the proper coffee shop feed is not built so a user's own ratings are simply stored in their profile. We are unsure if we will keep this UI but it demonstrates the functionality for the alpha release. The optional adding of pictures is also not yet fully functional. Bug fix and decision regarding UI will be finalized in beta.


## Beta Deviations
We did not have any significant deviations for beta

## Beta: Friends and Maps

- **Friends:** Open the tab or tap the Friends card in Profile. In **Find**, enable discovery and search for a teammate's exact username. Both accounts need to opt in before a request can be sent. **Requests** separates received and sent requests. The recipient can accept or decline, the sender can cancel, and either friend can remove the connection. Pull to refresh for updates. Profile counts accepted friends.
- **Maps:** In **Discover**, pick a location and radius, then switch between **List** and **Map**. The same café results and name filter power both views. The map outlines the selected radius, pins matching shops, and can recenter after panning. Open a list row or a pin's details button to go to the coffee shop's page, where the user can view the place or get walking directions in Apple Maps. Edit the radius in place with **Apply radius**. No extra map key or device-location permission is needed.

## Beta: Feed

- **Feed:** The Feed tab lists your own and your accepted friends' ratings, newest first. A rating with a comment or photo is a full card with the overall score, the three highest category scores, and the comment. Other ratings are one line: "tried a new spot" for a first rating (numbered by how many shops that friend has rated) or "is back at" for a shop they rated again. The button in the top right opens Friends. Pull to refresh.
- **Likes and comments** are display only for now. Cards show `likeCount` and `commentCount` from the rating if present, and nothing writes them yet.
- **Unique usernames:** Sign-up now claims `usernames/{lowercased username}` together with the profile, because the rules don't allow searching other people's profiles. Usernames are 1–30 letters, numbers, or underscores. Accounts created earlier register their username the next time they log in.

### Firebase setup

The app still needs its local, ignored `GoogleService-Info.plist`. `firebase/firestore.rules` is the complete Firestore ruleset for the shared project: users, usernames, ratings, and Friends. To deploy, paste it into the Firebase console (Firestore Database → Rules) and publish. Edit rules in this file first so the deployed rules and the emulator tests stay the same.

- **Ratings** can be read by their owner and by accepted friends (for Feed). Only the owner can change or delete one. Listing every rating in the project is not allowed.
- **Usernames** can be checked by any signed-in member and created once, only by the account whose profile has that username.

Friends search only finds members who turned on discovery. Accounts created before Friends existed need to open Friends → Find → **Enable friend discovery** before others can find them. Enabling requires a `name` and `username` in the user's profile. Very early accounts may be missing `name`, which shows "Your Blend profile is missing a name or username"; add the field to that user's document in the console.

The opt-in directory holds only name and username fields and is readable by signed-in Blend members. Email, phone, and private profile fields are never copied. Only the two participants can read a connection; its display names and usernames are retained for them while a request or friendship exists, even if one person hides from discovery. Firestore enforces a single document per pair and only the recipient can accept a pending request.

### Verify

With compatible Xcode and Firebase configured, try two beta accounts: enable discovery on both, send a request, accept it on the other account, then check the Friends list and Profile count. Also try declining, canceling, removing a friend, and hiding an account from search. Once two accounts are friends, rate a shop on one (with and without a comment) and pull to refresh Feed on the other. Try signing up with a username that's already taken, in different capitalization. For Discover, search near West Campus, Austin, compare pins and list results, change the name filter and radius, and open walking directions.

Run the rules tests with Node.js and Java against the local Firestore emulator:

```sh
test_dir="$(mktemp -d)"
cp firebase/{firestore.rules,*.rules.test.mjs,emulator.json} "$test_dir/"
cd "$test_dir"
npm install firebase-tools@14.27.0 @firebase/rules-unit-testing@5.0.0 firebase@12.6.0
npx firebase emulators:exec --config emulator.json --project demo-blend --only firestore \
  'node --test friends.rules.test.mjs feed.rules.test.mjs usernames.rules.test.mjs shops.rules.test.mjs'
```

Run the deterministic café filtering and feed checks on an Apple Silicon Mac with the macOS 26 SDK:

```sh
xcrun swiftc -target arm64-apple-macos26.0 -module-cache-path /tmp/blend-test-module-cache \
  blend-project/Models/CafeSearch.swift blend-project/Models/CafeSearchTile.swift Tests/CafeSearchTests.swift -o /tmp/blend-search-tests
/tmp/blend-search-tests
xcrun swiftc -target arm64-apple-macos26.0 -module-cache-path /tmp/blend-test-module-cache \
  blend-project/Models/FeedItem.swift blend-project/Models/FriendConnection.swift Tests/FeedItemTests.swift -o /tmp/blend-feed-tests
/tmp/blend-feed-tests
```

## Weighted Blend scores

New and updated ratings use a weighted average of category ratings:
`sum(category rating × weight) / sum(weights)`, on the original 0–5 scale.
The starting weights are product 40%, vibe 25%, service 15%, seating 10%,
and location 10%. These are product defaults, not inferred user preferences;
change `BlendScore.defaultWeights` to tune them. The pure scoring function
also accepts custom weights for future personalized scoring.

The Rate screen previews the weighted score and saves that same score (rounded
to one decimal) with `scoreMethod: weightedAverage-blank-categories-v2` and `scoreWeights`.
Zero stars in the rating form mean a blank category and are excluded, matching community averages.
At least one category must be rated before posting. Existing ratings with category data
are recalculated for display; stored documents are only changed when edited and posted again.
This adds category scoring, not a café recommendation or user matching system.
The general `weightedAverage` math helper still accepts explicit zero values; café star
controls use `starAverage` to exclude blank zero-star categories first. Missing categories
are excluded and remaining weights are normalized. Invalid ratings or weights and zero
total weight return no score.

Run the deterministic scoring checks:

```sh
xcrun swiftc blend-project/Models/BlendScore.swift Tests/BlendScoreTests.swift -o /tmp/blend-score-tests
/tmp/blend-score-tests
```

## Café page

- **Overall Blend rating** shows everyone's overall score and average for every category. **View your friends'
  ratings** opens their average and each friend's rating; it is hidden if no friend has rated the café. Blank (0-star) categories don't lower an average.
- Everyone's average comes from one document, `shops/{shopId}`, updated whenever a rating is posted, changed, or
  deleted. The friend list is remembered for five minutes. Friends' averages read only their ratings of this café.
- Older ratings from you and your friends are added to what you see right away. Ratings from older versions join the totals when their owner opens Profile or that café's page in this version.
- **Not rated yet:** only **Rate this café** shows.
- **Rated:** your scores, how many times you've been there, **Rate again**, and **Log visit**. The first rating counts as visit 1.
  Rating again doesn't add a visit. The count is `visitCount` on your rating, so deleting the rating resets it.

- **Photos** at the top come from your rating and your friends' ratings of the café (newest 12). They use ratings the
  page already reads, and only photos scrolled into view are downloaded. Other members' photos stay private.

```sh
xcrun swiftc -parse-as-library blend-project/Models/VisitCount.swift Tests/VisitCountTests.swift -o /tmp/blend-visit-tests
/tmp/blend-visit-tests
xcrun swiftc -parse-as-library blend-project/Models/CafePhoto.swift Tests/CafePhotoTests.swift -o /tmp/blend-photo-tests
/tmp/blend-photo-tests
xcrun swiftc -parse-as-library blend-project/Models/{BlendScore,ShopSummary,ShopSummary+Score}.swift \
  Tests/ShopSummaryTests.swift -o /tmp/blend-summary-tests && /tmp/blend-summary-tests
```

**More place details** opens Apple's native place sheet. Apple controls the
available business information. The map, directions, and existing contact actions
continue to use MapKit and system apps. No third-party places API key is required.

## Opening saved ratings

Tap a café card under **Your Ratings** in Profile to open the full saved review:
overall score, all five category scores, the complete comment, update date, and
the photo if it is already cached on this device. The page receives the rating
snapshot Profile already loaded; opening it starts no additional Firestore read
or image download. Cards show your photo, or category bars if there is none. Photos
download as their cards scroll into view. Tap **…** on a card to view or delete it.

## Friend profiles

Tap a friend in **Friends** to see their photo, bio, average stars per category, and ratings. Tap a rating for
the full review. **Unfriend** asks first, then removes the connection for both people.

Friends read the bio and photo from `friendProfiles/{uid}`, not `users/{uid}`, which also holds email and phone.
The app copies them there at launch and after Settings changes, so a friend's bio appears once they have opened
this version. **Publish the updated `firebase/firestore.rules` first**; until then, bios and photos stay blank.

```sh
xcrun swiftc -parse-as-library blend-project/Models/TasteProfile.swift Tests/TasteProfileTests.swift -o /tmp/blend-taste-tests
/tmp/blend-taste-tests
```

## Discover map filters

Discover groups overlapping café pins into numbered clusters. Tap a cluster to
zoom in; cafés at nearly the same location appear in a chooser so each remains
selectable. Individual pins still open the café page.

The rating filter offers **All cafés**, **Rated**, and **Not saved**. It uses only
the signed-in user's ratings already cached on this device; "Not saved" does not
mean the person has never visited or rated that café elsewhere. Filtering starts
no additional Firebase server reads. Returning from a rating page refreshes the
cached classification. The text search (**Name** or **Address**) combines with the rating filter, and the
list and map use the same results. The count shows filtered versus returned
cafés loaded so far within the selected radius. **Clear filters** clears the name/rating filters
and keeps the current location and radius.

Typing filters nearby cafés. Press Search (or **Search everywhere**) to look in any city or state. **Address** finds
cafés closest to a street address, city, or ZIP code. Apple Maps limits results per request, so cafés load
a page at a time, working outward: swipe near the bottom of the list, or tap **Load more cafés**. A page usually makes
up to 12 requests (14 for the first, or 26 if nothing is found yet). Typing only checks cafés already loaded, and
very crowded areas can still miss some.

Run the deterministic filter checks with the macOS 26 SDK:

```sh
xcrun swiftc -target arm64-apple-macos26.0 -module-cache-path /tmp/blend-filter-modules \
  blend-project/Models/CafeSearch.swift blend-project/Models/CafeResultFilter.swift \
  Tests/CafeResultFilterTests.swift -o /tmp/blend-filter-tests
/tmp/blend-filter-tests
```
