const test = require("node:test");
const assert = require("node:assert/strict");
const { initializeApp, deleteApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { syncRating } = require("./sync");
const { photoId } = require("./community");

test("emulator: repeated, out-of-order, edit, delete and photo opt-out", {
  skip: !process.env.FIRESTORE_EMULATOR_HOST
}, async () => {
  const app = initializeApp({ projectId: "demo-blend-community" }, "community-test");
  const db = getFirestore(app);
  const source = db.collection("ratings").doc("testuser_testcafe");
  const summary = db.collection("cafeCommunity").doc("testcafe");
  const photo = summary.collection("photos").doc(photoId(source.id));
  const timestamp = () => new Date();
  const sync = () => syncRating(db, source.id, "test-bucket", timestamp);
  try {
    await db.recursiveDelete(db.collection("cafeCommunity"));
    await db.recursiveDelete(db.collection("communityContributions"));
    await source.set({ userId: "testuser", shopId: "testcafe", score: 4,
      sharePhotoWithCommunity: true,
      photoURL: "https://firebasestorage.googleapis.com/v0/b/test-bucket/o/rating_images%2Ftestuser_testcafe.jpg?alt=media&token=x" });
    await Promise.all([sync(), sync(), sync()]);
    assert.equal((await summary.get()).data().ratingCount, 1);
    assert.equal((await summary.get()).data().average, 4);
    assert.equal((await photo.get()).exists, true);
    await source.update({ score: 2, sharePhotoWithCommunity: false });
    await sync();
    // A late duplicate sees current source data, not the previous score.
    await sync();
    assert.equal((await summary.get()).data().ratingCount, 1);
    assert.equal((await summary.get()).data().average, 2);
    assert.equal((await photo.get()).exists, false);
    await source.update({ shopId: "other" }); // Invalid source identity removes old contribution.
    await sync();
    assert.equal((await summary.get()).data().ratingCount, 0);
    await source.set({ userId: "testuser", shopId: "testcafe", score: 5 });
    await sync();
    await source.delete();
    await Promise.all([sync(), sync()]);
    assert.equal((await summary.get()).data().ratingCount, 0);
    assert.equal((await summary.get()).data().average, null);
  } finally {
    await deleteApp(app);
  }
});
