import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  arrayUnion, collection, deleteDoc, doc, getDoc, getDocs, increment, query, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';
import assert from 'node:assert/strict';
import { test } from 'node:test';

const categories = ['product', 'vibe', 'service', 'seating', 'location'];

// Same math as ShopSummary.change(from:to:) in the app.
function change(before, after) {
  const sums = {}, counts = {};
  for (const c of categories) {
    const b = before?.[c] ?? 0, a = after?.[c] ?? 0;
    sums[c] = increment(a - b);
    counts[c] = increment((a > 0 ? 1 : 0) - (b > 0 ? 1 : 0));
  }
  return { count: increment((after ? 1 : 0) - (before ? 1 : 0)), sums, counts };
}

const stars = (product, vibe, service, seating, location) => ({ product, vibe, service, seating, location });

test('shop totals stay in sync with ratings', async () => {
  const env = await initializeTestEnvironment({
    projectId: 'demo-blend-shops',
    firestore: { rules: readFileSync(new URL('./firestore.rules', import.meta.url), 'utf8') },
  });

  try {
    await env.clearFirestore();
    const db = Object.fromEntries(['alex', 'blair', 'casey'].map(id => [id, env.authenticatedContext(id).firestore()]));
    const rating = (actor, uid, shop = 'epoch') => doc(actor, 'ratings', `${uid}_${shop}`);
    const shop = (actor, id = 'epoch') => doc(actor, 'shops', id);
    const ratingData = (uid, ratings, extra = {}) => ({ userId: uid, shopId: 'epoch', shopName: 'Epoch', ratings, score: 4, inSummary: true, ...extra });
    const post = (actor, uid, before, after, { totals = change(before, after), data = ratingData(uid, after) } = {}) => {
      const batch = writeBatch(actor);
      batch.set(rating(actor, uid), data, { merge: true });
      if (totals) batch.set(shop(actor), totals, { merge: true });
      return batch.commit();
    };
    const totals = async () => {
      let data;
      await env.withSecurityRulesDisabled(async c => { data = (await getDoc(shop(c.firestore()))).data(); });
      return data;
    };

    await env.withSecurityRulesDisabled(async c => {
      await setDoc(doc(c.firestore(), 'friendConnections', 'alex:blair'), { sender: 'alex', recipient: 'blair', status: 'accepted' });
    });

    // A new counted rating must add itself to the totals, exactly.
    const alexFirst = stars(5, 4, 4, 3, 0);
    await assertFails(post(db.alex, 'alex', null, alexFirst, { totals: null }));
    await assertFails(post(db.alex, 'alex', null, alexFirst, { totals: { ...change(null, alexFirst), count: increment(2) } }));
    await assertFails(post(db.alex, 'alex', null, stars(9, 4, 4, 3, 0)));
    await assertFails(post(db.alex, 'alex', null, alexFirst, { totals: change(null, stars(5, 4, 4, 3, 1)) }), 'a 0-star category is not counted');
    await assertSucceeds(post(db.alex, 'alex', null, alexFirst));
    assert.deepEqual(await totals(), {
      count: 1,
      sums: stars(5, 4, 4, 3, 0),
      counts: stars(1, 1, 1, 1, 0),
    });

    // Another member's rating adds to the same totals.
    const blairFirst = stars(3, 5, 4, 5, 4);
    await assertSucceeds(post(db.blair, 'blair', null, blairFirst));

    // Re-rating changes the totals by the difference, and only then.
    const alexSecond = stars(4, 4, 4, 3, 5);
    await assertFails(post(db.alex, 'alex', alexFirst, alexSecond, { totals: null }));
    await assertFails(post(db.alex, 'alex', alexFirst, alexSecond, { totals: change(null, alexSecond) }));
    await assertSucceeds(post(db.alex, 'alex', alexFirst, alexSecond));
    await assertSucceeds(updateDoc(rating(db.alex, 'alex'), { comment: 'Edited comment only' }));
    assert.deepEqual(await totals(), {
      count: 2,
      sums: stars(7, 9, 8, 8, 9),
      counts: stars(2, 2, 2, 2, 2),
    });

    // Totals can't be changed on their own, or to cover someone else's rating.
    await assertFails(setDoc(shop(db.casey), { count: increment(1) }, { merge: true }));
    await assertFails(setDoc(shop(db.casey), change(null, stars(5, 5, 5, 5, 5)), { merge: true }));

    // Ratings must live at "<uid>_<shopId>" and can't be moved to another shop or owner.
    await assertFails(setDoc(doc(db.casey, 'ratings', 'casey_other'), ratingData('casey', stars(1, 1, 1, 1, 1), { inSummary: false })));
    await assertFails(updateDoc(rating(db.alex, 'alex'), { shopId: 'other' }));

    // Friends can still like a counted rating without touching the totals.
    await assertSucceeds(updateDoc(rating(db.blair, 'alex'), { likedBy: arrayUnion('blair') }));

    // Deleting a counted rating must take it back out.
    await assertFails(deleteDoc(rating(db.blair, 'blair')));
    const removeBlair = writeBatch(db.blair);
    removeBlair.delete(rating(db.blair, 'blair'));
    removeBlair.set(shop(db.blair), change(blairFirst, null), { merge: true });
    await assertSucceeds(removeBlair.commit());
    assert.deepEqual(await totals(), {
      count: 1,
      sums: alexSecond,
      counts: stars(1, 1, 1, 1, 1),
    });

    // Ratings from before totals existed: editable and deletable as before, counted once re-rated.
    await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'ratings', 'casey_epoch'),
      { userId: 'casey', shopId: 'epoch', shopName: 'Epoch', ratings: stars(2, 2, 2, 2, 2), score: 2 }));
    await assertSucceeds(updateDoc(rating(db.casey, 'casey'), { comment: 'old rating' }));
    await assertSucceeds(post(db.casey, 'casey', null, stars(3, 3, 3, 3, 3)));
    assert.equal((await totals()).count, 2);
    await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'ratings', 'blair_old'),
      { userId: 'blair', shopId: 'old', ratings: stars(1, 1, 1, 1, 1), score: 1 }));
    await assertSucceeds(deleteDoc(doc(db.blair, 'ratings', 'blair_old')));

    // Joining the totals without re-rating, including older ratings with missing categories.
    await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'ratings', 'blair_epoch'),
      { userId: 'blair', shopId: 'epoch', ratings: { vibe: 4 }, score: 4 }));
    const join = writeBatch(db.blair);
    join.update(rating(db.blair, 'blair'), { inSummary: true, ratings: stars(0, 4, 0, 0, 0) });
    join.set(shop(db.blair), change(null, stars(0, 4, 0, 0, 0)), { merge: true });
    await assertSucceeds(join.commit());
    assert.equal((await totals()).count, 3);
    await assertSucceeds(post(db.blair, 'blair', stars(0, 4, 0, 0, 0), stars(2, 4, 1, 0, 0)));
    await assertSucceeds(updateDoc(rating(db.blair, 'blair'), { visitCount: 2 }));

    // Shop page reads: totals for any member, and friends' ratings of the shop.
    await assertSucceeds(getDoc(shop(db.casey)));
    await assertFails(getDoc(shop(env.unauthenticatedContext().firestore())));
    const visitors = (actor, ids) => getDocs(query(collection(actor, 'ratings'), where('shopId', '==', 'epoch'), where('userId', 'in', ids)));
    await assertSucceeds(visitors(db.blair, ['alex']));
    await assertFails(visitors(db.blair, ['alex', 'casey']));
  } finally {
    await env.cleanup();
  }
});
