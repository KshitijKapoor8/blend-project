# Blend

**Group number:** [Insert Group Number]

**Team members:** Karnika Choudhury, Kshitij Kapoor, Aarnawa Koirala, Pranav Tonpe

**Name of project:** Blend

**Dependencies:**
- Xcode with macOS 26 SDK
- Swift
- Firebase / Cloud Firestore
- Node.js (for Firebase emulator tests)

## Special Instructions

- The application requires a local `GoogleService-Info.plist` file, which must be configured before running the application.
- The Firestore rules located in `firebase/firestore.rules` must be published to the Firebase console for the application features to work correctly.
- To test Friends functionality, use two separate accounts. Both accounts must enable friend discovery under Friends → Find before they can send friend requests to each other.
- To test Feed functionality, establish a friendship between two accounts, submit a coffee shop rating on one account, and verify that the rating appears in the other account's Feed.
- To test Blend functionality, establish a friendship and select an accepted friend from the Blend tab.
- Nearby leaderboard participation is disabled by default. Users must explicitly opt in through Ranks → Nearby → Join nearby rankings.
- The application uses Apple Maps and MapKit for coffee shop discovery, maps, and directions. No third-party places API key is required.
- Firebase emulator tests require Node.js and the Firebase emulator dependencies documented below.

## Feature Description

| Feature | Description | Release planned | Release actual | Deviations (if any) | Who/Percentage worked on |
|---|---|---|---|---|---|
| Registration / Login | Allows users to create an account and log into the application. Usernames are unique and registered during account creation or the next login for older accounts. | Alpha | Final | Unique username registration was added in a later release. | Karnika Choudhury (100%) |
| Settings | Allows users to manage their account settings and preferences, including updating their coffee preferences and managing their account. | Alpha | Final | Additional coffee preference customization was added in a later release. | Karnika Choudhury (100%) |
| Leaderboard / Ranks | Allows users to view rankings based on the number of distinct coffee shops rated by friends. Users can optionally participate in nearby rankings and view limited public profiles of other participants. | Not specified | Final | Nearby participation is disabled by default and requires explicit user consent. Approximate location information is shared rather than exact addresses. | Karnika Choudhury (100%) |
| Profile | Allows users to view their personal information, profile picture, bio, saved ratings, visited coffee shops, and coffee preferences. Users can open, edit, and delete saved reviews. | Alpha | Final | Additional functionality was added in later releases, including friend profiles, saved review pages, and personalized coffee preferences. | Kshitij Kapoor, Pranav Tonpe |
| Friends | Allows users to discover other users, send and receive friend requests, accept or decline requests, cancel pending requests, and remove existing friendships. Users can also view their friends' profiles and ratings. | Beta | Final | Users must enable friend discovery to appear in searches. Older accounts may need to register their username or update missing profile information. | Kshitij Kapoor (100%) |
| Feed | Displays ratings and activity from the user and their accepted friends, ordered by newest activity. Users can like and comment on posts and view their friends' coffee shop experiences. | Beta | Final | Likes, comments, and profile picture functionality were incorporated in later releases. | Kshitij Kapoor (100%) |
| Ratings | Allows users to rate coffee shops across five categories: product, vibe, service, seating, and location. Users can leave comments, upload photos, edit ratings, and log repeat visits. | Alpha | Final | Weighted category scoring, community averages, and visit tracking were added in later releases. Optional photo functionality was not fully functional in Alpha. | Aarnawa Koirala (100%) |
| Firebase Setup | Configures Firebase and Firestore to store user profiles, ratings, friendships, coffee shop information, and social interactions. Includes database security rules to protect user information. | Alpha | Final | Additional Firestore rules were introduced to support friends, likes, comments, leaderboards, and personalized preferences. | Aarnawa Koirala (100%) |
| Discover | Allows users to discover nearby coffee shops using location, search, and radius filters. Users can browse coffee shops in list or map view and access individual coffee shop pages. | Alpha | Final | The Discover page initially did not use the radius stored in the user's profile. Additional search, filtering, and personalized recommendations were added in later releases. | Aarnawa Koirala, Pranav Tonpe |
| Discover Map | Allows users to view nearby coffee shops on an interactive map. Includes map pins, clusters, radius visualization, search filters, and the ability to access walking directions through Apple Maps. | Beta | Final | Additional map functionality was added, including clustering overlapping pins and filtering coffee shops by rating status. | Pranav Tonpe (100%) |
| Blend Algorithm | Calculates compatibility between two friends based on their individual coffee preferences and ratings. Generates personalized coffee shop recommendations based on shared experiences and individual preferences. | Not planned but added as an extra feature | Final | Recommendations may include estimated scores when users have limited rating history. Estimates are clearly distinguished from actual ratings. | Pranav Tonpe (100%) |
| Personalized Coffee Preferences | Allows users to customize the importance of five coffee shop categories: product, vibe, service, seating, and location. These preferences influence personalized recommendations and Blend scores. | Not planned but added as an extra feature | Final | Users without saved preferences receive default category weights. Older preference records are also supported. | Karnika Choudhury (100%) |
| Likes and Comments | Allows users to like and comment on ratings and activity posts in the Feed. Supports comment threads, comment deletion, and moderation by rating owners. | Not planned but added as an extra feature | Final | Comments are only accessible to the rating owner and their accepted friends. Comment editing is not supported. | Kshitij Kapoor (100%) |
| Friend Profiles | Allows users to view their friends' profile pictures, bios, average ratings across coffee categories, and individual coffee shop reviews. | Not planned but added as an extra feature | Final | Friend profile information is stored separately from private user information to protect personal data. | Kshitij Kapoor (100%) |

## Team Contributions

**Karnika Choudhury (25%)**
- Worked on Settings functionality.
- Implemented Registration functionality.
- Worked on Leaderboard functionality.

**Kshitij Kapoor (25%)**
- Worked on the Profile page.
- Implemented Friends functionality.
- Created the Feed page and its functionality.

**Aarnawa Koirala (25%)**
- Worked on the Ratings page.
- Set up Firebase.
- Worked on part of the Discover page.

**Pranav Tonpe (25%)**
- Implemented the Blend algorithm.
- Worked on the Discover map.
- Cleaned up and improved the Profile page.

## Alpha Deviations

- **Discover radius:** The Discover page was initially expected to use the radius stored in the user's profile. This was a minor issue planned for the next release.
- **Ratings:** The proper coffee shop feed had not yet been implemented, so users' ratings were temporarily stored in their profiles. Optional photo functionality was also not fully functional. These issues were planned to be addressed in Beta.

## Beta Deviations

There were no significant deviations for Beta.

## Testing and Verification

### Friends and Feed
- Enable friend discovery on two separate accounts.
- Send a friend request from one account and accept it from the other.
- Test declining, canceling, and removing friend requests.
- Verify that accepted friends appear in the Friends list and Profile count.
- Submit a coffee shop rating and verify that it appears in the other user's Feed.
- Test liking and unliking posts.
- Test posting and deleting comments.

### Discover and Maps
- Search for coffee shops near a selected location.
- Compare the List and Map views.
- Test changing the search radius and filtering by coffee shop name.
- Test selecting map pins and opening individual coffee shop pages.
- Verify that walking directions open through Apple Maps.
- Test map clustering and rating filters.

### Blend
- Establish a friendship between two accounts.
- Select an accepted friend from the Blend tab.
- Compare individual coffee preferences and ratings.
- Verify the calculated taste match and personalized coffee shop recommendations.
- Test recommendations for coffee shops rated by only one of the two users.

### Firebase Rules Tests

Run the Firestore rules tests using Node.js and the local Firebase emulator:

```bash
test_dir="$(mktemp -d)"
cp firebase/{firestore.rules,*.rules.test.mjs,emulator.json} "$test_dir/"
cd "$test_dir"

npm install firebase-tools@14.27.0 @firebase/rules-unit-testing@5.0.0 firebase@12.6.0

npx firebase emulators:exec --config emulator.json --project demo-blend --only firestore \
  'node --test friends.rules.test.mjs feed.rules.test.mjs usernames.rules.test.mjs shops.rules.test.mjs'
