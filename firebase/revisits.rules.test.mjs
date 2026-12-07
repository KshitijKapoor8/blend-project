import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { arrayUnion, doc, getDoc, increment, serverTimestamp, setDoc, updateDoc, writeBatch } from 'firebase/firestore';
import assert from 'node:assert/strict';
import { test } from 'node:test';

const categories = ['product', 'vibe', 'service', 'seating', 'location'];
const stars = (product, vibe, service, seating, location) => ({ product, vibe, service, seating, location });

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

// Mirrors RateViewController.saveRating + RatingActivity.counts: the exact batch the app commits.
async function postRating(actor, uid, ratings, { revisit = false, comment = '' } = {}) {
  const ref = doc(actor, 'ratings', `${uid}_epoch`);
  const snapshot = await getDoc(ref);
  const existing = snapshot.exists() ? snapshot.data() : null;
  const data = {
    userId: uid, shopId: 'epoch', shopName: 'Epoch', ratings, inSummary: true, score: 4, comment,
    updatedAt: serverTimestamp(),
  };
  const given = (r) => Math.max(1, r?.ratingCount ?? 1);
  const visits = (r) => Math.max(1, r?.visitCount ?? 1);
  if (!existing) {
    Object.assign(data, { visitCount: 1, ratingCount: 1, activity: 'new', postedAt: serverTimestamp() });
  } else if (revisit) {
    Object.assign(data, {
      visitCount: visits(existing) + 1, ratingCount: given(existing) + 1, activity: 'revisit', postedAt: serverTimestamp(),
    });
  }
  const batch = writeBatch(actor);
  if (existing) {
    batch.set(ref, data, { merge: true });
  } else {
    data.createdAt = serverTimestamp();
    batch.set(ref, data);
    batch.set(doc(actor, 'users', uid), { shopsVisitedCount: increment(1) }, { merge: true });
  }
  const before = existing?.inSummary === true ? existing.ratings : null;
  // ShopService.add skips the write when nothing changes (same stars, already counted).
  const same = before && categories.every(c => (before[c] ?? 0) === (ratings[c] ?? 0));
  if (!same) batch.set(doc(actor, 'shops', 'epoch'), change(before, ratings), { merge: true });
  await batch.commit();
}

test('first ratings, revisits and edits are stored with the right counts', async () => {
  const env = await initializeTestEnvironment({
    projectId: 'demo-blend-revisits',
    firestore: { rules: readFileSync(new URL('./firestore.rules', import.meta.url), 'utf8') },
  });

  try {
    await env.clearFirestore();
    const db = Object.fromEntries(['alex', 'blair', 'casey'].map(id => [id, env.authenticatedContext(id).firestore()]));
    const stored = async (path) => {
      let data;
      await env.withSecurityRulesDisabled(async c => { data = (await getDoc(doc(c.firestore(), path))).data(); });
      return data;
    };
    await env.withSecurityRulesDisabled(async c => {
      await setDoc(doc(c.firestore(), 'friendConnections', 'alex:blair'), { sender: 'alex', recipient: 'blair', status: 'accepted' });
    });

    // First rating: visit 1, rating 1, posted to the Feed, counted in the shop's totals.
    await assertSucceeds(postRating(db.alex, 'alex', stars(5, 4, 4, 3, 0)));
    let rating = await stored('ratings/alex_epoch');
    assert.equal(rating.activity, 'new');
    assert.equal(rating.visitCount, 1);
    assert.equal(rating.ratingCount, 1);
    assert.ok(rating.postedAt && rating.createdAt && rating.updatedAt, 'server timestamps set');
    const firstPosted = rating.postedAt.toMillis();
    assert.equal((await stored('shops/epoch')).count, 1);
    assert.equal((await stored('users/alex')).shopsVisitedCount, 1);

    // Plain edit: new stars, same counts, Feed post keeps its time; totals swap old stars for new.
    await new Promise(r => setTimeout(r, 20));
    await assertSucceeds(postRating(db.alex, 'alex', stars(4, 4, 4, 3, 2), { comment: 'typo fixed' }));
    rating = await stored('ratings/alex_epoch');
    assert.equal(rating.activity, 'new');
    assert.equal(rating.visitCount, 1);
    assert.equal(rating.ratingCount, 1);
    assert.equal(rating.postedAt.toMillis(), firstPosted, 'edit does not repost');
    assert.equal(rating.comment, 'typo fixed');
    let shop = await stored('shops/epoch');
    assert.equal(shop.count, 1, 'still one rating in totals');
    assert.equal(shop.sums.product, 4);
    assert.equal(shop.counts.location, 1);

    // Revisit: visit 2, rating 2, reposted; totals still count Alex once.
    await new Promise(r => setTimeout(r, 20));
    await assertSucceeds(postRating(db.alex, 'alex', stars(5, 5, 4, 3, 2), { revisit: true }));
    rating = await stored('ratings/alex_epoch');
    assert.equal(rating.activity, 'revisit');
    assert.equal(rating.visitCount, 2);
    assert.equal(rating.ratingCount, 2);
    assert.ok(rating.postedAt.toMillis() > firstPosted, 'revisit reposts');
    assert.equal(rating.createdAt.toMillis(), (await stored('ratings/alex_epoch')).createdAt.toMillis());
    shop = await stored('shops/epoch');
    assert.equal(shop.count, 1, 'a revisit replaces your stars, not adds a second rating');
    assert.equal(shop.sums.vibe, 5);
    assert.equal((await stored('users/alex')).shopsVisitedCount, 1, 'revisit is not a new shop');

    // Same stars on a revisit: no totals write needed, counts still go up.
    await assertSucceeds(postRating(db.alex, 'alex', stars(5, 5, 4, 3, 2), { revisit: true }));
    rating = await stored('ratings/alex_epoch');
    assert.equal(rating.visitCount, 3);
    assert.equal(rating.ratingCount, 3);

    // Friends can read the new fields for their Feed, and liking doesn't touch them.
    const seen = (await assertSucceeds(getDoc(doc(db.blair, 'ratings', 'alex_epoch')))).data();
    assert.equal(seen.activity, 'revisit');
    await assertSucceeds(updateDoc(doc(db.blair, 'ratings', 'alex_epoch'), { likedBy: arrayUnion('blair') }));
    assert.equal((await stored('ratings/alex_epoch')).postedAt.toMillis(), rating.postedAt.toMillis());
    // Friends and strangers can't fake a revisit on someone else's rating.
    await assertFails(updateDoc(doc(db.blair, 'ratings', 'alex_epoch'), { ratingCount: 99 }));
    await assertFails(updateDoc(doc(db.casey, 'ratings', 'alex_epoch'), { activity: 'revisit' }));

    // A rating saved before this change (no activity/ratingCount/visitCount) revisits as visit 2, rating 2.
    await env.withSecurityRulesDisabled(async c => {
      await setDoc(doc(c.firestore(), 'ratings', 'blair_epoch'), {
        userId: 'blair', shopId: 'epoch', shopName: 'Epoch', ratings: stars(3, 3, 3, 3, 3), score: 3,
      });
    });
    await assertSucceeds(postRating(db.blair, 'blair', stars(4, 3, 3, 3, 3), { revisit: true }));
    const legacy = await stored('ratings/blair_epoch');
    assert.equal(legacy.visitCount, 2);
    assert.equal(legacy.ratingCount, 2);
    assert.equal(legacy.activity, 'revisit');
    assert.equal(legacy.inSummary, true);
    assert.equal((await stored('shops/epoch')).count, 2, 'older rating joins the totals when re-rated');
  } finally {
    await env.cleanup();
  }
});
