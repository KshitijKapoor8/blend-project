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

- **Friends:** Tap the person-plus button in Feed or the Friends card in Profile. In **Find**, enable discovery and search for a teammate's exact username. Both accounts need to opt in before a request can be sent. **Requests** separates received and sent requests. The recipient can accept or decline, the sender can cancel, and either friend can remove the connection. Pull to refresh for updates. Profile counts accepted friends.
- **Maps:** In **Discover**, pick a location and radius, then switch between **List** and **Map**. The same café results and name filter power both views. The map outlines the selected radius, pins matching shops, and can recenter after panning. Open a list row or a pin's details button to go to the coffee shop's page, where the user can view the place or get walking directions in Apple Maps. Edit the radius in place with **Apply radius**. No extra map key or device-location permission is needed.

## Beta: Feed

- **Feed:** The Feed tab lists your own and your accepted friends' ratings, newest first. A rating (a first rating or an edit) is always a full "rated" card with the overall score, the three highest category scores, and any photo and comment. A revisit or logged visit is always one line, "is back at", with a small "Nth visit" box and the score, even if it has a comment or photo. The button in the top right opens Friends. Pull to refresh.
- **Likes:** Tap the heart on a review or activity card to like or unlike it. Each rating stores a `likedBy` list of user IDs, and the count is the number of unique IDs. Friends can add or remove only their own ID, and liking doesn't move the post in the feed.
- **Unique usernames:** Sign-up now claims `usernames/{lowercased username}` together with the profile, because the rules don't allow searching other people's profiles. Usernames are 1–30 letters, numbers, or underscores. Accounts created earlier register their username the next time they log in.

### Firebase setup

The app still needs its local, ignored `GoogleService-Info.plist`. `firebase/firestore.rules` is the complete Firestore ruleset for the shared project: users, usernames, ratings, and Friends. To deploy, paste it into the Firebase console (Firestore Database → Rules) and publish. Edit rules in this file first so the deployed rules and the emulator tests stay the same.

- **Ratings** can be read by their owner and by accepted friends (for Feed). Only the owner can change or delete one, except that friends can add or remove their own like. Listing every rating in the project is not allowed.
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
  blend-project/Models/{BlendScore,VisitCount,RatingActivity,FeedItem,FriendConnection}.swift Tests/FeedItemTests.swift -o /tmp/blend-feed-tests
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
- **Rated:** your scores, how many times you've been there, **Edit rating**, and **Log visit**. The first rating counts as visit 1.
  The count is `visitCount` on your rating, so deleting the rating resets it. Your own review page (open a shop from
  Profile) has the same two buttons.
- **Log visit** adds one visit without changing your scores and posts it to the Feed: friends see "is back at" with a
  small "2nd visit" (3rd, 4th, …) box. It sets `activity` to "revisit" and `postedAt` to now, and leaves `updatedAt`
  and your Ratings count alone. It runs in a transaction that refuses if there's no rating (`VisitLogService`).
- **Edit rating** opens the Rate screen. With **Mark as a revisit** off it's an edit: your scores change, the Feed post
  keeps its place, no visit is added, and the post becomes a full rating card. Older ratings keep their previous feed
  date on their first edit, too. With the switch on, the visit count and your Ratings count go up by one, and it posts
  "is back at". Saves read and update the rating and community totals in a transaction, so concurrent saves retry
  without losing counts. The rating stores `activity` ("new", "revisit" or "edit"), `postedAt` (the Feed sorts by it),
  and `ratingCount`. Ratings saved before this count as one rating and show as rating cards.
- **A first visit is always a rating:** the Rate screen needs at least one star, and the Firestore rules refuse
  a new rating without one. **Log visit** only appears once you've rated the café.
- **Profile** counts **Shops** (one per rating) and **Ratings** (first ratings plus revisits) from your ratings, and
  lists **Shops you've visited** with each shop's visit count.

- **Photos** at the top come from your rating and your friends' ratings of the café (newest 12). They use ratings the
  page already reads, and only photos scrolled into view are downloaded. Other members' photos stay private.

```sh
xcrun swiftc -parse-as-library blend-project/Models/VisitCount.swift Tests/VisitCountTests.swift -o /tmp/blend-visit-tests
/tmp/blend-visit-tests
xcrun swiftc -parse-as-library blend-project/Models/{VisitCount,RatingActivity}.swift Tests/RatingActivityTests.swift \
  -o /tmp/blend-activity-tests && /tmp/blend-activity-tests
xcrun swiftc -parse-as-library blend-project/Models/CafePhoto.swift Tests/CafePhotoTests.swift -o /tmp/blend-photo-tests
/tmp/blend-photo-tests
xcrun swiftc -parse-as-library blend-project/Models/{BlendScore,ShopSummary,ShopSummary+Score}.swift \
  Tests/ShopSummaryTests.swift -o /tmp/blend-summary-tests && /tmp/blend-summary-tests
```

**More place details** opens Apple's native place sheet. Apple controls the
available business information. The map, directions, and existing contact actions
continue to use MapKit and system apps. No third-party places API key is required.

## Opening saved ratings

Profile shows **Your taste** first, then **Shops you've visited**. Tap a café card to open the full
saved review: overall score, the five category scores, the comment, and the photo if it is already cached
on this device, each in its own box. The page receives the rating snapshot Profile already loaded; opening it
starts no additional Firestore read or image download. Cards show your photo, or category bars if there is
none. Photos download as their cards scroll into view. Tap **…** on a card to view, edit, or delete it;
**Edit rating** is also on the review page, which reloads that one rating when you come back.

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

## Discover home and taste picks

Discover opens on a short home screen: the location chip, a search bar, **Picked for your taste**,
and **Near you**. To stay quick it looks only at the closest cafés: one Apple Maps nearby request
(with a text-search fallback if that returns nothing), then the community totals (`shops/{id}`) for
the nearest 10, read in parallel and from cache when possible. Near you lists the 3 closest with their
community score. Up to 4 street-level Look Around pictures are requested for the cards on screen; cafés
without Apple imagery keep the cup placeholder. The search bar and **See all** under Near you open the full
list/map below. Pull to refresh reloads.

The pick (`TastePicker` in `Models/TastePick.swift`) scores each of those cafés by weighting its community
category averages with your **Coffee preferences** (or the default weights if you haven't set any):
`fit = BlendScore.weightedAverage(category averages, your weights)`. To keep one glowing review from winning,
the fit is pulled toward an average café: `(fit × ratings + 3.5 × 2) / (ratings + 2)`. Match % is
`fit / 5`. Cafés you've already rated go after new ones; ties go to the closer café. "Because you value …" names
the category you weigh most among those the café rates 4+ in. **See all** lists every scored café.

After sign-up or login, anyone without saved preferences sees the preferences survey once per session
("Skip for now" closes it). Saving updates Discover's picks right away.

```sh
xcrun swiftc -target arm64-apple-macos26.0 -module-cache-path /tmp/blend-filter-modules \
  blend-project/Models/{CafeSearch,BlendScore,ShopSummary,TastePick}.swift Tests/TastePickTests.swift \
  -o /tmp/blend-pick-tests && /tmp/blend-pick-tests
```

## Discover map filters

Discover groups overlapping café pins into numbered clusters. Tap a cluster to
zoom in; cafés at nearly the same location appear in a chooser so each remains
selectable. Individual pins still open the café page.

The rating filter offers **All cafés**, **Rated**, and **Not saved**. It uses only
the signed-in user's ratings already cached on this device; "Not saved" does not
mean the person has never visited or rated that café elsewhere. Filtering starts
no additional Firebase server reads. Returning from a rating page refreshes the
cached classification. The search box matches a café's name or address and combines with the rating filter, and the
list and map use the same results. The count shows filtered versus returned
cafés loaded so far within the selected radius. **Clear filters** clears the name/rating filters
and keeps the current location and radius.

Typing filters nearby cafés. Press Search (or the arrow beside the search box) to look in any city or state: the
same text finds cafés by name and, when it reads like a place (a street address, "City, ST", or ZIP code), the cafés
closest to it. **List** and **Map** switch between views of the same results. Apple Maps limits results per request, so cafés load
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

## Feed likes, comments, and friend Blends

This branch incorporates the pending **Feed branch PR #14** instead of duplicating
its heart implementation, preserving its author history and the current rules.
Both full reviews and compact activity cards now have heart and comment controls.
Both card types display the author’s saved profile photo, with initials while loading or
when no valid photo is available. Own photos come from the signed-in user’s profile;
friends’ photos come only from their accepted-friend shared profiles. Each visible author
is loaded once per feed refresh, images use the existing memory cache, and reuse cancels
old requests and rejects late results. Pull to refresh after changing a profile photo.
A heart toggles your ID atomically in `likedBy`; its count is the number of unique
IDs. Only one like operation per post is allowed at a time, and a failed operation
rolls back the visible change. Likes and comments do not move the rating in Feed.

**Comments** opens a thread with the latest 50 comments, pulled on opening or
manual refresh. Comments contain only author ID, text, and server timestamp;
display names come from names already available to the viewer. Posts accept
1–500 UTF-16 code units (ordinary letters count once; many emoji count twice) after trimming whitespace. A failed post preserves the
draft. Authors can delete their comments, and rating owners can moderate them.
Comment edits are intentionally unsupported. The audience is the rating owner and
their accepted friends; strangers and pending friends cannot read or post.
The comment control does not display an invented global count. Owners can open
their own thread from Profile → Your Ratings → Read or reply to comments.

The **Blend** tab sits between Feed and Friends, keeping the existing palette
and Venn artwork. Choose an accepted friend, then tap **Blend with …**.
The app refreshes accepted-friend links and both rating histories online, using the
existing cache when offline. Visiting Feed first is not required. Both rating histories
load in parallel. The two small coffee-preference records use Firestore's default source
(refresh online, existing cache offline). No server function is used. These reads
and survey saves count toward ordinary Firestore usage; there is no new paid API/service.

- Per-person fit scores call `BlendScore.weightedAverage` with that person's survey weights.
  Without a saved survey, defaults are product 40%, vibe 25%, service 15%, seating 10%,
  location 10%. Missing/blank categories are excluded and remaining weights are renormalized.
- The two-person score weights each person's score equally.
- Taste match is the average agreement at shared cafés:
  `100 × (1 − weighted absolute category difference / 5)`. No cosine similarity.
  The screen states how many shared cafés support it; no percentage is invented
  when there are no comparable shared ratings.
- A café tried only by the friend can be suggested as **New to you**. Its observed
  category ratings are weighted by the viewer’s priorities; no minimum history is required.
  With at least three usable ratings each, the existing history adjustment is applied:
  observed category score plus the difference in usual category ratings, clamped to 0–5.
  Predictions are labeled estimated and do not create reviews or affect taste match.
- The model scores the union of both histories. The results page and share sheet show
  only **Both rated** or **New to you**; viewer-only cafés are excluded. Neither-visited
  cafés are never invented. Ties use café IDs for stable order. No distances are invented.
- **Share this Blend** opens the system share sheet. It does not automatically
  send a message, create an invitation, or add a chat backend.

### Deployment and usage

No Cloud Functions, storage setup, or new third-party dependency is needed.
Likes and comment actions use the existing Firestore database and count toward
its current usage/billing allowances; they are not a project-wide free-usage cap.
The comment rules in `firebase/firestore.rules` must be published before comments
work against the live project. They preserve existing like and shop-total rules.
Review against the live rules first; this branch does not auto-deploy or merge
another teammate's PR.

### Checks

```sh
xcrun swiftc blend-project/Models/BlendScore.swift blend-project/Models/CoffeePreferences.swift blend-project/Models/FriendBlend.swift \
  blend-project/Models/FeedComment.swift Tests/FriendBlendTests.swift -o /tmp/friend-blend-tests
/tmp/friend-blend-tests
```

The existing feed checks remain in `Tests/FeedItemTests.swift`. Run
`firebase/comments.rules.test.mjs` alongside the existing rules suites in the
local emulator using the rules-test dependencies documented above. These checks
cover audience restrictions, forged authors, whitespace/length/Unicode limits,
query bounds, server timestamps, immutable comments, and deletion permissions.

Hosted simulator UI checks are provided in `Tests/SocialBlendViewTests.swift`.
Add that file, plus the test doubles in `Tests/Fixtures/`, to an XCTest unit-test target
hosted by the app (with `@testable import blend_project`). Each hosted test's fixture classes
live in their own files there, one class per file, as the coding standard requires. It injects fixture comment/Blend services and
disables Firestore networking before UI actions. The checks cover heart/comment
callbacks and cell reuse, successful and failed comment posting, friend selection,
the Venn result layout, and the five-tab navigation. An isolated hosted target
was used for verification so the shipping Xcode project is not reconfigured.

## Leaderboard review fixes (based on PR #24)

Friends ranks count distinct rating document IDs (one user/shop pair), so different locations
with the same café name count separately. Nearby participation is **off by default**. Choose
**Ranks → Nearby → Join nearby rankings** to share your profile name, café count, and Discover
search coordinate rounded to about 1 km. The saved address/place name is never published.
**Leave nearby rankings** removes the public record and disables participation in the same
batch; failed changes are shown rather than silently claiming success. Startup does not
publish or refresh a nearby profile. Participating profiles update when their owner refreshes
Nearby; the UI explains that counts/locations may be stale and that results are a bounded
sample of at most 100 profiles in the latitude band around the search, filtered by radius.

Publish the updated `firebase/firestore.rules` with the app change. The rules allow bounded
signed-in queries, require ownership and explicit private-profile consent for writes, validate
fields/counts/coarse coordinates/timestamps, reject address fields, and enforce removal of the
nearby record when opting out or deleting the private profile. No Cloud Function or paid
places API is added. Existing Firestore operations count toward the project's usage limits;
this is not a spending cap. No production deployment is performed by this PR.

`Tests/FeedItemTests.swift` covers same-name locations and renamed shops.
`Tests/LeaderboardTests.swift` is for a hosted XCTest target and covers refresh races,
cancellation, join/leave/failure behavior, and Ranks/Friends navigation.
Run `firebase/nearby.rules.test.mjs` alongside the five existing emulator suites.

Nearby leaderboard rows open a limited public profile with the public name and café count.
The page refreshes the public record and friendship status; it does not read a stranger's
private profile, bio, photos, or ratings. Members who have both enabled friend discovery can
send a request using the existing Friends service. If your discovery is off, enabling it
requires a separate confirmation and does not automatically send a request. Pending requests
are labeled and cannot be resent. Accepted friends can open the existing full friend profile;
turning off discovery does not revoke an already accepted friendship. Members who left Nearby
show an unavailable state rather than stale profile content. Tests are in
`Tests/NearbyMemberViewTests.swift` for a hosted XCTest target.

Blend recommendations show separate approximate straight-line miles for you and the selected
friend. Your origin is the saved Discover coordinate; the friend's origin is an opted-in Nearby
profile already in Firestore's local cache and updated within 24 hours (future timestamps beyond
five minutes are rejected). The Blend flow never falls back to the server for location data.
Café coordinates are saved with future ratings made from a café detail page, within the existing
rating write. Older ratings without coordinates, missing origins, and stale shared locations
show `distance unavailable`; no coordinates are guessed or geocoded. Distances do not affect
scores/order and are not driving or walking routes. Calculation uses on-device Core Location,
with no paid directions API or Cloud Function. Existing database writes/storage still follow
Firebase usage limits. Regression coverage is in `Tests/FriendBlendTests.swift` and the hosted
`Tests/NearbyMemberViewTests.swift`.

The Blend result screen keeps only the match, café cards, individual scores/distances, and
share action; the scoring and distance explanations are documented here instead of in bottom
footnotes. The compact card spacing groups recommendations and separates the share button.


Friend management opens in a separate sheet from Feed’s person-plus button or Profile’s
Friends card (the existing Blend shortcut uses the same sheet). Done or a swipe down returns
to the original tab and navigation position. Ranks has no friend-management button or Friends
screen in its stack; it remains focused on Friends/Nearby rankings and member profiles.
Pending friend-request badges are displayed on Feed. No database/rules changes are needed
for this navigation update.


## Personalized coffee preferences

The first Blend visit offers optional **Set preferences / Not now** actions. Skipping or
successfully making a first Blend hides the prompt, and account creation has no added step.
**Profile → Settings → Coffee preferences** is the permanent edit/reset entry point.
The five sliders assign percentage shares in 5-point steps, with +/− controls for exact
adjustments. The other categories rebalance proportionally in whole steps to keep the total
at 100%, with at least 5% each (maximum 80% for one category). The editor starts with the
actual default mix: 40%, 25%, 15%, 10%, 10%. Use default priorities deletes the custom record.
Older 1–5 surveys keep their exact scoring until edited; the editor shows their rounded 5%
mix and explains that Save applies it. Loading failures prevent accidental replacement of
existing answers; failed saves preserve the form for retry.

`coffeePreferences/{uid}` contains a five-key `percentages` map and a server timestamp.
The new client/rules also read older `importance` records, preserving their exact weights
until resaved. Older app versions that only understand importance records must be updated
to read the new percentage format.
Owners can edit/reset, accepted friends can read an individual record for Blend, and others
(including pending friends) cannot read. Collection listing is denied. Publish the included
rules before rolling out this client. The service loads both preference records when creating
a Blend, refreshing online and using existing cache offline. A missing record uses defaults;
a failed/malformed read is not silently treated as a completed survey. Review documents,
review score calculations, and community averages are unchanged.

Each fit is the weighted average of that person's observed categories, or a clearly labeled
category-based estimate when they have not rated the café, optionally adjusted using
both people’s rating histories when each has at least three usable ratings. Pair score is the equal average of
the two fits. The taste-match label remains as requested; its percentage compares category
ratings at shared cafés with the mean of both normalized priority vectors. Identical café
ratings can therefore give 100% taste match while different priorities give different fit
scores. The optional info button explains this distinction without restoring bottom footnotes.
Priority-status text is omitted from results, and the percentage/caption use a compact centered
layout constrained to the Venn overlap; the full percentage remains available to VoiceOver.

These are stated importance preferences plus limited observed experiences, not a validated
measure of complete taste or guaranteed future enjoyment. Visited cafés are a selected sample,
and historical mean adjustments are estimates. For example, with only coffee 5/5 and vibe
2/5 rated, importance 4:1 gives fit 4.4 while importance 1:4 gives fit 2.6; together is 3.5.

Checks: the pure FriendBlend suite covers normalization, differing personal fits, ranking
changes, estimated fits, default review scoring, symmetry, missing categories, distances,
5% rebalancing across every category and target, and legacy survey weights.
`Tests/CoffeePreferencesViewTests.swift` covers first-use skip, 5% buttons/VoiceOver, editor/save/reset/failure,
Settings wiring, and the unchanged taste-match label. `firebase/preferences.rules.test.mjs`
covers validation, ownership, accepted-friend privacy, revoked access, and reset behavior.
