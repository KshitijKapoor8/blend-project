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

- **Feed:** The Feed tab lists your accepted friends' ratings, newest first. A rating with a comment or photo is a full card with the overall score, the three highest category scores, and the comment. Other ratings are one line: "tried a new spot" for a first rating (numbered by how many shops that friend has rated) or "is back at" for a shop they rated again. The button in the top right opens Friends. Pull to refresh.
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
  'node --test friends.rules.test.mjs feed.rules.test.mjs usernames.rules.test.mjs'
```

Run the deterministic café filtering and feed checks on an Apple Silicon Mac with the macOS 26 SDK:

```sh
xcrun swiftc -target arm64-apple-macos26.0 -module-cache-path /tmp/blend-test-module-cache \
  blend-project/Models/CafeSearch.swift Tests/CafeSearchTests.swift -o /tmp/blend-search-tests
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
to one decimal) with `scoreMethod: weightedAverage-v1` and `scoreWeights`.
Existing ratings retain their previous score until edited and posted again.
This adds category scoring, not a café recommendation or user matching system.
Missing categories are excluded and remaining weights are normalized; explicit
zero ratings count. Invalid ratings or weights and zero total weight return no score.

Run the deterministic scoring checks:

```sh
xcrun swiftc blend-project/Models/BlendScore.swift Tests/BlendScoreTests.swift -o /tmp/blend-score-tests
/tmp/blend-score-tests
```

## Café community details

The café page separates **Your rating** from **Blend community**, which shows the
average of members' saved overall scores and the number of contributing ratings.
It refreshes via snapshot listeners while the page is visible. **More place details**
opens Apple's native place sheet using the selected map item; Apple controls which
business information is available.

A horizontal gallery shows up to 12 recently updated photos explicitly shared by
Blend members. The Rate form includes an off-by-default **Share my rating photo**
switch. Existing photos are not opted in automatically. Turning sharing off or
deleting a rating removes its gallery entry when the backend processes the write.
Download links already shared with other people are not revoked by this switch.

### Backend activation

The app reads only the public-within-Blend projection at
`cafeCommunity/{shopId}` and its `photos` subcollection. Raw ratings retain their
existing owner/friend permissions. Clients cannot write summaries or photos.
A Firestore-triggered Admin function maintains totals and a private
`communityContributions` ledger transactionally; repeated events are safe and
always use the latest rating. The summary updates asynchronously after a post.

The function and new rules must be deployed before the community sections work
in a real Firebase project. No external places API key is needed. Functions
deployment requires a billing-enabled Firebase project and permission to deploy.
Review the complete rules against the deployed version before publishing them.

From `firebase/`, using your intended Firebase project ID:

```sh
cd functions
npm ci
cd ..
firebase deploy --project YOUR_PROJECT_ID --only functions:community,firestore:rules
```

After deployment, seed the summary from existing ratings with Admin credentials.
Set `GOOGLE_CLOUD_PROJECT` to the intended project and `FIREBASE_CONFIG` to a JSON
object containing its `projectId` and `storageBucket`, then run
`node functions/backfill.js`. The script is paginated, repeatable, and does not
modify source ratings or opt any photos into sharing.

### Community checks

```sh
cd firebase/functions
npm ci
npm test
```

The pure scoring/projection tests run without Firebase access. The integration
test `sync.test.js` runs only when `FIRESTORE_EMULATOR_HOST` is set. To run it
together with `firebase/community.rules.test.mjs`, use a local Firestore emulator,
install the same rules-test dependencies documented above, and use
`node --test --test-concurrency=1` so their demo-project fixtures run sequentially.
Always use a demo project for these tests; the integration test clears its
community-summary and contribution collections.
