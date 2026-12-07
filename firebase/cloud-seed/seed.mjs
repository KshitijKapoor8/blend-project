// Seeds the fake community into the LIVE Firebase project from blend-project/GoogleService-Info.plist.
// Every write is made as the fake user it belongs to, through the deployed security rules, the same way
// the app writes it. Safe to re-run: existing accounts, ratings and friendships are skipped.
//
//   node seed.mjs --dry-run              print the plan, write nothing
//   node seed.mjs --limit 1              seed only the first person (smoke test)
//   node seed.mjs --invite <username>    also send friend requests to your account (accept them in the app)
//   node cleanup.mjs                     remove everything this created
import { initializeApp } from 'firebase/app';
import { getAuth, createUserWithEmailAndPassword, signInWithEmailAndPassword, signOut } from 'firebase/auth';
import {
  getFirestore, doc, getDoc, getDocs, collection, query, where, or, limit, writeBatch, increment,
  serverTimestamp, Timestamp, updateDoc, setDoc, terminate
} from 'firebase/firestore';
import { cafes, categories, people, friendships, friendCount, ratings, defaultWeights } from './people.mjs';
import { firebaseConfig, loadAccounts, saveAccounts } from './config.mjs';
import { connectEmulatorsIfRequested } from './config.mjs';

const args = process.argv.slice(2);
const dryRun = args.includes('--dry-run');
const only = args.includes('--limit') ? Number(args[args.indexOf('--limit') + 1]) : people.length;
const invite = args.includes('--invite') ? args[args.indexOf('--invite') + 1]?.toLowerCase() : null;
const selected = people.slice(0, only);
console.log(`${dryRun ? 'DRY RUN: ' : ''}${selected.length} people, ` +
  `${friendships.filter(([a, b]) => a < only && b < only).length} friendships, ` +
  `${ratings.filter(r => r.person < only).length} ratings across ${cafes.length} cafés` +
  (invite ? `, friend requests to @${invite}` : ''));
if (dryRun) process.exit(0);

const config = firebaseConfig();
console.log(`Project: ${config.projectId}`);
const app = initializeApp(config);
const auth = getAuth(app);
const db = getFirestore(app);
if (await connectEmulatorsIfRequested(auth, db)) console.log('Using local emulators, not the live project.');
const accounts = loadAccounts();

async function signInAs(person) {
  if (auth.currentUser?.email === person.email) return auth.currentUser.uid;
  await signOut(auth);
  try {
    return (await signInWithEmailAndPassword(auth, person.email, accounts.password)).user.uid;
  } catch (error) {
    if (!['auth/invalid-credential', 'auth/user-not-found'].includes(error.code)) throw error;
    return (await createUserWithEmailAndPassword(auth, person.email, accounts.password)).user.uid;
  }
}

// 1. Accounts and profiles, written like SignUpViewController, plus friend discovery and a bio.
for (const person of selected) {
  const uid = await signInAs(person);
  accounts.users[person.username] = { uid, email: person.email, name: person.name };
  saveAccounts(accounts);
  const profileRef = doc(db, 'users', uid);
  if (!(await getDoc(profileRef)).exists()) {
    const claim = await getDoc(doc(db, 'usernames', person.username));
    if (claim.exists() && claim.data().uid !== uid) throw Error(`@${person.username} is taken by a real account`);
    const batch = writeBatch(db);
    batch.set(profileRef, {
      name: person.name, username: person.username, usernameLower: person.username, email: person.email,
      phone: '', bio: person.bio, photoURL: '', shopsVisitedCount: 0, createdAt: serverTimestamp(), seeded: true
    });
    batch.set(doc(db, 'usernames', person.username), { uid });
    await batch.commit();
  }
  await setDoc(doc(db, 'friendDirectory', uid), { name: person.name, username: person.username, usernameLower: person.username });
  await setDoc(doc(db, 'friendProfiles', uid), { bio: person.bio, photoURL: '' });
  console.log(`account  @${person.username}`);
}

// 2. Ratings, written like RateViewController: the rating, the café's totals and the visit count together.
const uidOf = index => accounts.users[people[index].username].uid;
for (const person of selected) {
  const uid = await signInAs(person);
  for (const rating of ratings.filter(r => r.person === person.index)) {
    const ref = doc(db, 'ratings', `${uid}_${rating.cafe.id}`);
    if ((await getDoc(ref)).exists()) continue;
    const when = Timestamp.fromDate(rating.date);
    const batch = writeBatch(db);
    batch.set(ref, {
      userId: uid, shopId: rating.cafe.id, shopName: rating.cafe.name,
      shopLocation: { latitude: rating.cafe.latitude, longitude: rating.cafe.longitude },
      ratings: rating.stars, inSummary: true, score: rating.score,
      scoreMethod: 'weightedAverage-blank-categories-v2', scoreWeights: defaultWeights,
      comment: rating.comment, visitCount: 1, ratingCount: 1, activity: 'new',
      createdAt: when, updatedAt: when, postedAt: when
    });
    batch.set(doc(db, 'shops', rating.cafe.id), {
      count: increment(1),
      sums: Object.fromEntries(categories.map(c => [c, increment(rating.stars[c])])),
      counts: Object.fromEntries(categories.map(c => [c, increment(rating.stars[c] > 0 ? 1 : 0)]))
    }, { merge: true });
    batch.set(doc(db, 'users', uid), { shopsVisitedCount: increment(1) }, { merge: true });
    await batch.commit();
  }
  console.log(`ratings  @${person.username}`);
}

// A connection that doesn't exist can't be read, so look one up the way the app does: list your own.
async function connection(uid, id) {
  const mine = await getDocs(query(collection(db, 'friendConnections'),
    or(where('sender', '==', uid), where('recipient', '==', uid))));
  return mine.docs.find(d => d.id === id)?.data() ?? null;
}

// 3. Friendships: the lower-numbered person sends the request, the other accepts it.
const profileOf = index => ({ name: people[index].name, username: people[index].username });
const pairs = friendships.filter(([a, b]) => a < only && b < only);
for (const [a, b] of pairs) {
  const [sender, recipient] = [a, b];
  const id = [uidOf(sender), uidOf(recipient)].sort().join(':');
  await signInAs(people[sender]);
  const ref = doc(db, 'friendConnections', id);
  const existing = await connection(uidOf(sender), id);
  if (!existing) {
    await setDoc(ref, {
      sender: uidOf(sender), recipient: uidOf(recipient), status: 'pending', createdAt: serverTimestamp(),
      senderProfile: profileOf(sender), recipientProfile: profileOf(recipient)
    });
  }
  if (existing?.status !== 'accepted') {
    await signInAs(people[recipient]);
    await updateDoc(ref, { status: 'accepted' });
  }
  console.log(`friends  @${people[sender].username} + @${people[recipient].username}`);
}

// 4. Requests to your own account from four people who have only 3 friends. Accept them in the app.
if (invite) {
  await signInAs(selected[0]);
  const found = await getDocs(query(collection(db, 'friendDirectory'), where('usernameLower', '==', invite), limit(1)));
  if (found.empty) {
    console.log(`@${invite} isn't discoverable. In the app: Friends → Find → Enable friend discovery, then re-run.`);
  } else {
    const you = found.docs[0];
    const inviters = selected.filter(p => friendCount(p.index) === 3).slice(0, 4);
    for (const person of inviters) {
      const uid = await signInAs(person);
      const ref = doc(db, 'friendConnections', [uid, you.id].sort().join(':'));
      if (!(await connection(uid, ref.id))) {
        await setDoc(ref, {
          sender: uid, recipient: you.id, status: 'pending', createdAt: serverTimestamp(),
          senderProfile: profileOf(person.index),
          recipientProfile: { name: you.data().name, username: you.data().username }
        });
      }
      console.log(`request  @${person.username} → @${invite}`);
    }
    accounts.invited = you.id;
    saveAccounts(accounts);
  }
}

await signOut(auth);
await terminate(db);
console.log('Done.');
process.exit(0);
