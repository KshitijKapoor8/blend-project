import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { arrayRemove, arrayUnion, collection, deleteDoc, doc, getDoc, getDocs, query, setDoc, updateDoc, where } from 'firebase/firestore';
import { test } from 'node:test';

test('ratings are readable by their owner and accepted friends only', async () => {
  const env = await initializeTestEnvironment({
    projectId: 'demo-blend-feed',
    firestore: { rules: readFileSync(new URL('./firestore.rules', import.meta.url), 'utf8') },
  });

  try {
    await env.clearFirestore();
    const db = Object.fromEntries(['alex', 'blair', 'casey', 'drew'].map(id => [id, env.authenticatedContext(id).firestore()]));
    const ratings = (actor) => collection(actor, 'ratings');

    await env.withSecurityRulesDisabled(async context => {
      const admin = context.firestore();
      for (const id of ['alex', 'blair', 'casey', 'drew']) {
        await setDoc(doc(admin, 'ratings', id + '_epoch'), { userId: id, shopId: 'epoch', shopName: 'Epoch', score: 4 });
      }
      // alex and blair are friends; alex has only a pending request to casey.
      await setDoc(doc(admin, 'friendConnections', 'alex:blair'), { sender: 'alex', recipient: 'blair', status: 'accepted' });
      await setDoc(doc(admin, 'friendConnections', 'alex:casey'), { sender: 'alex', recipient: 'casey', status: 'pending' });
    });

    // Profile: own ratings.
    await assertSucceeds(getDocs(query(ratings(db.alex), where('userId', '==', 'alex'))));
    await assertSucceeds(getDoc(doc(db.alex, 'ratings', 'alex_new-shop')));

    // Feed: accepted friends, in both directions.
    await assertSucceeds(getDocs(query(ratings(db.alex), where('userId', 'in', ['blair']))));
    await assertSucceeds(getDocs(query(ratings(db.blair), where('userId', 'in', ['alex']))));
    await assertSucceeds(getDoc(doc(db.alex, 'ratings', 'blair_epoch')));

    // Not friends yet, or never connected.
    await assertFails(getDocs(query(ratings(db.alex), where('userId', 'in', ['blair', 'casey']))));
    await assertFails(getDocs(query(ratings(db.alex), where('userId', '==', 'drew'))));
    await assertFails(getDoc(doc(db.alex, 'ratings', 'drew_epoch')));

    // Listing everything is no longer allowed.
    await assertFails(getDocs(ratings(db.alex)));

    // Café page: friends' ratings of one shop, and logging your own visits.
    const atEpoch = (actor, ids) => getDocs(query(ratings(actor), where('userId', 'in', ids), where('shopId', '==', 'epoch')));
    await assertSucceeds(atEpoch(db.alex, ['blair']));
    await assertFails(atEpoch(db.alex, ['blair', 'drew']));
    await assertSucceeds(updateDoc(doc(db.alex, 'ratings', 'alex_epoch'), { visitCount: 2 }));
    await assertFails(updateDoc(doc(db.alex, 'ratings', 'blair_epoch'), { visitCount: 2 }));

    // Friend profile: same query the profile screen uses.
    await assertSucceeds(getDocs(query(ratings(db.alex), where('userId', '==', 'blair'))));
    const shared = (actor, uid) => doc(actor, 'friendProfiles', uid);
    await assertSucceeds(getDoc(shared(db.alex, 'blair'))); // not published yet
    for (const id of ['blair', 'casey']) {
      await assertSucceeds(setDoc(shared(db[id], id), { bio: 'Coffee', photoURL: '' }));
    }
    await assertSucceeds(getDoc(shared(db.alex, 'blair')));
    await assertFails(getDoc(shared(db.alex, 'casey'))); // pending only
    await assertFails(getDoc(shared(db.drew, 'blair')));
    await assertFails(getDoc(doc(db.alex, 'users', 'blair'))); // email and phone stay private
    await assertFails(getDocs(collection(db.alex, 'friendProfiles')));
    await assertFails(setDoc(shared(db.alex, 'blair'), { bio: 'Fake', photoURL: '' }));
    await assertFails(setDoc(shared(db.blair, 'blair'), { bio: 'Coffee', photoURL: '', email: 'b@example.test' }));

    // Friends can read but not change each other's ratings.
    await assertFails(setDoc(doc(db.alex, 'ratings', 'blair_epoch'), { userId: 'blair', score: 1 }));
    await assertFails(updateDoc(doc(db.alex, 'ratings', 'blair_epoch'), { score: 1 }));

    // Likes: friends add or remove only their own uid.
    const blairs = (actor) => doc(actor, 'ratings', 'blair_epoch');
    await assertSucceeds(updateDoc(blairs(db.alex), { likedBy: arrayUnion('alex') }));
    await assertSucceeds(updateDoc(blairs(db.alex), { likedBy: arrayUnion('alex') }));
    await assertFails(updateDoc(blairs(db.alex), { likedBy: arrayUnion('casey') }));
    await assertFails(updateDoc(blairs(db.alex), { likedBy: ['alex', 'alex'] }));
    await assertFails(updateDoc(blairs(db.alex), { likedBy: arrayUnion('alex'), score: 5 }));
    await assertFails(updateDoc(blairs(db.casey), { likedBy: arrayUnion('casey') }));
    await assertFails(updateDoc(doc(db.alex, 'ratings', 'drew_epoch'), { likedBy: arrayUnion('alex') }));
    await env.withSecurityRulesDisabled(c => updateDoc(blairs(c.firestore()), { likedBy: arrayUnion('drew') }));
    await assertFails(updateDoc(blairs(db.alex), { likedBy: arrayRemove('drew') }));
    await assertSucceeds(updateDoc(blairs(db.alex), { likedBy: arrayRemove('alex') }));
    await assertSucceeds(updateDoc(blairs(db.blair), { score: 5 }));

    // Unfriending ends access for both.
    await assertSucceeds(deleteDoc(doc(db.alex, 'friendConnections', 'alex:blair')));
    await assertFails(getDoc(shared(db.alex, 'blair')));
    await assertFails(getDocs(query(ratings(db.blair), where('userId', '==', 'alex'))));
  } finally {
    await env.cleanup();
  }
});
