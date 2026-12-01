const test = require("node:test");
const assert = require("node:assert/strict");
const { contribution, adjustSummary } = require("./community");
const rating = { userId: "u", shopId: "cafe", score: 4 };
const url = "https://firebasestorage.googleapis.com/v0/b/test-bucket/o/rating_images%2Fu_cafe.jpg?alt=media&token=abc";
test("only explicitly shared, owned storage photos are projected", () => {
  assert.equal(contribution({ ...rating, photoURL: url }, "u_cafe", "test-bucket").photoURL, null);
  assert.equal(contribution({ ...rating, photoURL: url, sharePhotoWithCommunity: true },
    "u_cafe", "test-bucket").photoURL, url);
  for (const photoURL of ["https://evil.test/photo", url.replace("u_cafe", "other")]) {
    assert.equal(contribution({ ...rating, photoURL, sharePhotoWithCommunity: true },
      "u_cafe", "test-bucket").photoURL, null);
  }
});
test("invalid scores and identities cannot contribute", () => {
  for (const score of [-1, 6, NaN, Infinity, "4"]) {
    assert.equal(contribution({ ...rating, score }, "u_cafe", "test-bucket"), null);
  }
  assert.equal(contribution(rating, "other_cafe", "test-bucket"), null);
});
test("create, edit and delete adjust sum and count", () => {
  let summary = adjustSummary(null, null, { score: 4 });
  summary = adjustSummary(summary, null, { score: 2 });
  assert.equal(summary.average, 3);
  summary = adjustSummary(summary, { score: 4 }, { score: 5 });
  assert.equal(summary.average, 3.5);
  assert.equal(summary.ratingCount, 2);
  summary = adjustSummary(summary, { score: 5 }, null);
  assert.equal(summary.average, 2);
  summary = adjustSummary(summary, { score: 2 }, null);
  assert.deepEqual(summary, { ratingCount: 0, scoreSum: 0, average: null });
});
