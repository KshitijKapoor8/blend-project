import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { arrayUnion, doc, getDoc, increment, serverTimestamp, setDoc, updateDoc, runTransaction, Timestamp } from 'firebase/firestore';
import assert from 'node:assert/strict';
import { test } from 'node:test';

const categories = ['product', 'vibe', 'service', 'seating', 'location'];
const stars = (product, vibe, service, seating, location) => ({ product, vibe, service, seating, location });

// Same persistence contract as the native transaction; tests assert user-visible invariants.
async function postRating(actor, uid, ratings, { revisit = false, comment = '', afterRead = async () => {} } = {}) {
  const ref = doc(actor, 'ratings', `${uid}_epoch`);
  await runTransaction(actor, async transaction => {
    const snapshot = await transaction.get(ref);
    const existing = snapshot.exists() ? snapshot.data() : null;
    await afterRead();
    const data = {
      userId: uid, shopId: 'epoch', shopName: 'Epoch', ratings, inSummary: true, score: 4, comment,
      updatedAt: serverTimestamp(),
    };
    const given = r => Math.max(1, r?.ratingCount ?? 1);
    const visits = r => Math.max(1, r?.visitCount ?? 1);
    if (!existing || revisit) {
      Object.assign(data, {visitCount: existing ? visits(existing) + 1 : 1,
        ratingCount: existing ? given(existing) + 1 : 1, activity: existing ? 'revisit' : 'new', postedAt: serverTimestamp()});
    } else {
      data.activity = 'edit';
      if (!(existing.postedAt instanceof Timestamp)) data.postedAt = existing.updatedAt ?? existing.createdAt ?? Timestamp.now();
    }
    const before = existing?.inSummary === true ? existing.ratings : null;
    const same = before && categories.every(c => (before[c] ?? 0) === (ratings[c] ?? 0));
    if (!same) {
      const shopRef=doc(actor,'shops','epoch');
      const shop=(await transaction.get(shopRef)).data() ?? {count:0,sums:{},counts:{}};
      transaction.set(shopRef,{count:shop.count+(existing?.inSummary===true?0:1),
        sums:Object.fromEntries(categories.map(c=>[c,(shop.sums[c]??0)+(ratings[c]??0)-(before?.[c]??0)])),
        counts:Object.fromEntries(categories.map(c=>[c,(shop.counts[c]??0)+(ratings[c]>0?1:0)-(before?.[c]>0?1:0)]))});
    }
    if (existing) {
      transaction.set(ref, data, {merge: true});
    } else {
      data.createdAt = serverTimestamp();
      transaction.set(ref, data);
      transaction.set(doc(actor, 'users', uid), {shopsVisitedCount: increment(1)}, {merge: true});
    }

  });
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

    // A first visit has to be a rating: no stars, no rating.
    await assertFails(postRating(db.alex, 'alex', stars(0, 0, 0, 0, 0)));
    await assertFails(setDoc(doc(db.alex, 'ratings', 'alex_epoch'),
      { userId: 'alex', shopId: 'epoch', shopName: 'Epoch', visitCount: 1 }), 'no visit-only first record');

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
    assert.equal(rating.activity, 'edit', 'an edit is shown as a rating');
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


test('editing an older rating keeps its feed date and shows it as a rating', async () => {
  const env = await initializeTestEnvironment({projectId:'demo-blend-legacy-edit-fix',firestore:{rules:readFileSync(new URL('./firestore.rules',import.meta.url),'utf8')}});
  try {
    await env.clearFirestore();
    const actor=env.authenticatedContext('alex').firestore();
    for (const oldRevisit of [false,true]) {
      await env.clearFirestore();
      const createdAt=Timestamp.fromMillis(Date.now()-172800000);
      const updatedAt=oldRevisit?Timestamp.fromMillis(createdAt.toMillis()+86400000):createdAt;
      await env.withSecurityRulesDisabled(async c=>{
        await setDoc(doc(c.firestore(),'ratings/alex_epoch'),{userId:'alex',shopId:'epoch',shopName:'Epoch',ratings:stars(3,3,3,3,3),score:3,createdAt,updatedAt,visitCount:4});
      });
      await postRating(actor,'alex',stars(4,4,4,4,4),{comment:'Typo fixed'});
      const first=(await getDoc(doc(actor,'ratings/alex_epoch'))).data();
      assert.equal(first.postedAt.toMillis(),updatedAt.toMillis());
      assert.equal(first.activity,'edit');
      assert.equal(first.visitCount,4);
      await postRating(actor,'alex',stars(5,4,4,4,4),{comment:'Second edit'});
      const second=(await getDoc(doc(actor,'ratings/alex_epoch'))).data();
      assert.equal(second.postedAt.toMillis(),updatedAt.toMillis());
      assert.equal(second.activity,first.activity);
    }
  } finally {await env.cleanup();}
});

test('quiet visits and simultaneous revisits retain every visit and one community contribution', async () => {
  const env = await initializeTestEnvironment({projectId:'demo-blend-atomic-visit-fix',firestore:{rules:readFileSync(new URL('./firestore.rules',import.meta.url),'utf8')}});
  try {
    await env.clearFirestore();
    const actor=env.authenticatedContext('alex').firestore();
    const otherDevice=env.authenticatedContext('alex').firestore();
    const ref=doc(actor,'ratings/alex_epoch');
    await postRating(actor,'alex',stars(4,4,4,4,4));
    let quietVisitAdded=false,attempts=0;
    await postRating(actor,'alex',stars(4,4,4,4,4),{revisit:true,afterRead:async()=>{
      attempts++;
      if(quietVisitAdded)return;
      quietVisitAdded=true;
      await runTransaction(otherDevice,async tx=>{
        const otherRef=doc(otherDevice,'ratings/alex_epoch');
        const current=await tx.get(otherRef);
        tx.update(otherRef,{visitCount:current.data().visitCount+1});
      });
    }});
    let data=(await getDoc(ref)).data();
    assert.ok(attempts>1,'stale revisit read retries after a quiet visit');
    assert.equal(data.visitCount,3,'first + quiet visit + revisit');
    assert.equal(data.ratingCount,2,'quiet visit is not another rating');
    await Promise.all([
      postRating(actor,'alex',stars(5,4,4,4,4),{revisit:true}),
      postRating(otherDevice,'alex',stars(3,4,4,4,4),{revisit:true})
    ]);
    data=(await getDoc(ref)).data();
    const shop=(await getDoc(doc(actor,'shops/epoch'))).data();
    assert.equal(data.visitCount,5);
    assert.equal(data.ratingCount,4);
    assert.equal(shop.count,1);
    assert.equal(shop.sums.product,data.ratings.product);
    assert.equal(shop.counts.product,1);
  } finally {await env.cleanup();}
});
