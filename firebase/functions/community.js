"use strict";

const { createHash } = require("node:crypto");

// This projection contains no comments, category ratings, or profile information.
function contribution(rating, ratingId, bucket) {
  if (!rating || typeof rating.shopId !== "string" || !rating.shopId ||
      rating.shopId.includes("/") || typeof rating.userId !== "string" ||
      ratingId !== rating.userId + "_" + rating.shopId ||
      typeof rating.score !== "number" || !Number.isFinite(rating.score) ||
      rating.score < 0 || rating.score > 5) return null;

  let photoURL = null;
  if (rating.sharePhotoWithCommunity === true && typeof rating.photoURL === "string") {
    try {
      const url = new URL(rating.photoURL);
      const path = "/v0/b/" + bucket + "/o/" +
        encodeURIComponent("rating_images/" + ratingId + ".jpg");
      if (url.protocol === "https:" && url.hostname === "firebasestorage.googleapis.com" &&
          url.pathname === path && url.searchParams.get("alt") === "media") {
        photoURL = rating.photoURL;
      }
    } catch {}
  }
  return { shopId: rating.shopId, score: rating.score, photoURL };
}

function adjustSummary(summary, previous, current) {
  const count = (summary?.ratingCount ?? 0) + (current ? 1 : 0) - (previous ? 1 : 0);
  const sum = (summary?.scoreSum ?? 0) + (current?.score ?? 0) - (previous?.score ?? 0);
  if (count < 0 || !Number.isFinite(sum)) throw new Error("Invalid community totals");
  return {
    ratingCount: count,
    scoreSum: count === 0 ? 0 : Math.max(0, sum),
    average: count === 0 ? null : Math.max(0, sum) / count
  };
}

function photoId(ratingId) {
  return createHash("sha256").update(ratingId).digest("hex");
}

module.exports = { contribution, adjustSummary, photoId };
