// Removes everything seed.mjs created, signing in as each fake user from accounts.local.json:
// their ratings (taking their stars back out of each café's totals), friendships, friend requests to
// you, discovery entry, bio, username, profile, and finally the account itself.
//   node cleanup.mjs
import { existsSync } from 'node:fs';
import { initializeApp } from 'firebase/app';
import { getAuth, signInWithEmailAndPassword, signOut, deleteUser } from 'firebase/auth';
import {
  getFirestore, doc, getDocs, collection, query, where, or, writeBatch, increment, deleteDoc, terminate
} from 'firebase/firestore';
import { categories } from './people.mjs';
import { accountsFile, firebaseConfig, loadAccounts, saveAccounts } from './config.mjs';
import { connectEmulatorsIfRequested } from './config.mjs';

if (!existsSync(accountsFile)) {
  console.log('No accounts.local.json: nothing to clean up.');
  process.exit(0);
}
const accounts = loadAccounts();
const app = initializeApp(firebaseConfig());
const auth = getAuth(app);
const db = getFirestore(app);
if (await connectEmulatorsIfRequested(auth, db)) console.log('Using local emulators, not the live project.');

for (const [username, account] of Object.entries(accounts.users)) {
  await signOut(auth);
  let uid;
  try {
    uid = (await signInWithEmailAndPassword(auth, account.email, accounts.password)).user.uid;
  } catch (error) {
    console.log(`skip     @${username} (${error.code})`);
    continue;
  }
  const ratings = await getDocs(query(collection(db, 'ratings'), where('userId', '==', uid)));
  for (const rating of ratings.docs) {
    const data = rating.data();
    const batch = writeBatch(db);
    batch.delete(rating.ref);
    if (data.inSummary === true) {
      batch.set(doc(db, 'shops', data.shopId), {
        count: increment(-1),
        sums: Object.fromEntries(categories.map(c => [c, increment(-(data.ratings[c] ?? 0))])),
        counts: Object.fromEntries(categories.map(c => [c, increment((data.ratings[c] ?? 0) > 0 ? -1 : 0)]))
      }, { merge: true });
    }
    await batch.commit();
  }
  const links = await getDocs(query(collection(db, 'friendConnections'),
    or(where('sender', '==', uid), where('recipient', '==', uid))));
  for (const link of links.docs) await deleteDoc(link.ref);
  await deleteDoc(doc(db, 'friendDirectory', uid));
  await deleteDoc(doc(db, 'friendProfiles', uid));
  await deleteDoc(doc(db, 'usernames', username));
  await deleteDoc(doc(db, 'users', uid));
  await deleteUser(auth.currentUser);
  delete accounts.users[username];
  saveAccounts(accounts);
  console.log(`removed  @${username} (${ratings.size} ratings, ${links.size} friendships)`);
}

await terminate(db);
console.log(Object.keys(accounts.users).length ? 'Some accounts were skipped; see above.' : 'All seeded data removed.');
process.exit(0);
