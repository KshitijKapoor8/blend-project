"use strict";

const { contribution, adjustSummary, photoId } = require("./community");

async function syncRating(db, ratingId, bucket, timestamp) {
  const sourceRef = db.collection("ratings").doc(ratingId);
  const stateRef = db.collection("communityContributions").doc(ratingId);
  await db.runTransaction(async transaction => {
    const source = await transaction.get(sourceRef);
    const state = await transaction.get(stateRef);
    const previous = state.exists ? state.data() : null;
    const current = contribution(source.exists ? source.data() : null, ratingId, bucket);
    if (JSON.stringify(previous) === JSON.stringify(current)) return;
    const shops = [...new Set([previous?.shopId, current?.shopId].filter(Boolean))];
    // Firestore requires every transaction read before any write.
    const summaries = [];
    for (const shop of shops) {
      const ref = db.collection("cafeCommunity").doc(shop);
      summaries.push({ shop, ref, snapshot: await transaction.get(ref) });
    }
    for (const { shop, ref, snapshot } of summaries) {
      const before = previous?.shopId === shop ? previous : null;
      const after = current?.shopId === shop ? current : null;
      const totals = adjustSummary(snapshot.exists ? snapshot.data() : null, before, after);
      transaction.set(ref, { ...totals, updatedAt: timestamp() });
      const photoRef = ref.collection("photos").doc(photoId(ratingId));
      if (after?.photoURL) {
        transaction.set(photoRef, { url: after.photoURL, updatedAt: timestamp() });
      } else {
        transaction.delete(photoRef);
      }
    }
    if (current) transaction.set(stateRef, current);
    else transaction.delete(stateRef);
  });
}

module.exports = { syncRating };
