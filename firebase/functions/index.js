"use strict";

const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { onDocumentWritten } = require("firebase-functions/v2/firestore");
const { syncRating } = require("./sync");
const app = initializeApp();
const db = getFirestore();

// Read the latest source inside the transaction, rather than trusting event order.
// The private projection makes duplicate deliveries and retries idempotent.
exports.updateCafeCommunity = onDocumentWritten(
  { document: "ratings/{ratingId}", retry: true },
  async event => syncRating(db, event.params.ratingId, app.options.storageBucket,
                           () => FieldValue.serverTimestamp())
);
