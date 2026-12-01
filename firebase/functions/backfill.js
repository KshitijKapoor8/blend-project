"use strict";

// Run with Admin credentials against the intended project, after deploying the trigger.
// Repeated runs are safe; this does not modify source ratings or opt photos into sharing.
const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue, FieldPath } = require("firebase-admin/firestore");
const { syncRating } = require("./sync");
const app = initializeApp();
const db = getFirestore();
(async () => {
  let cursor;
  let processed = 0;
  while (true) {
    let query = db.collection("ratings").orderBy(FieldPath.documentId()).limit(200);
    if (cursor) query = query.startAfter(cursor);
    const page = await query.get();
    if (page.empty) break;
    for (const rating of page.docs) {
      await syncRating(db, rating.id, app.options.storageBucket, () => FieldValue.serverTimestamp());
      processed += 1;
    }
    cursor = page.docs[page.docs.length - 1];
  }
  console.log("Processed " + processed + " ratings.");
})().catch(error => { console.error(error); process.exitCode = 1; });
