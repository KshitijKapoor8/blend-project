import { readFileSync } from "node:fs";
import { test } from "node:test";
import { initializeTestEnvironment, assertFails, assertSucceeds } from "@firebase/rules-unit-testing";
import { doc, collection, setDoc, getDoc, getDocs, query, limit } from "firebase/firestore";

test("community summaries share only the public projection", async () => {
  const env = await initializeTestEnvironment({
    projectId: "demo-blend-community",
    firestore: { rules: readFileSync(new URL("./firestore.rules", import.meta.url), "utf8") }
  });
  try {
    const user = env.authenticatedContext("reader").firestore();
    const guest = env.unauthenticatedContext().firestore();
    await env.withSecurityRulesDisabled(async context => {
      const db = context.firestore();
      await setDoc(doc(db, "cafeCommunity/testcafe"), { ratingCount: 1, average: 4 });
      await setDoc(doc(db, "cafeCommunity/testcafe/photos/shared"), { url: "https://example.test/photo" });
      await setDoc(doc(db, "communityContributions/secret"), { score: 4 });
      await setDoc(doc(db, "ratings/private"), { userId: "other", score: 4, comment: "private" });
    });
    await assertSucceeds(getDoc(doc(user, "cafeCommunity/testcafe")));
    await assertSucceeds(getDocs(query(collection(user, "cafeCommunity/testcafe/photos"), limit(12))));
    await assertFails(getDocs(collection(user, "cafeCommunity/testcafe/photos")));
    await assertFails(getDoc(doc(guest, "cafeCommunity/testcafe")));
    await assertFails(getDoc(doc(user, "communityContributions/secret")));
    await assertFails(getDoc(doc(user, "ratings/private")));
    await assertFails(setDoc(doc(user, "cafeCommunity/testcafe"), { average: 5 }));
    await assertFails(setDoc(doc(user, "cafeCommunity/testcafe/photos/fake"), { url: "fake" }));
  } finally {
    await env.cleanup();
  }
});
