import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, collection, getDoc, getDocs, query, limit, setDoc, updateDoc, deleteDoc, serverTimestamp } from 'firebase/firestore';

test('comments restrict audience, authors, length, timestamps and moderation', async () => {
  const env = await initializeTestEnvironment({
    projectId: 'demo-blend-comments',
    firestore: { rules: readFileSync(new URL('./firestore.rules', import.meta.url), 'utf8') }
  });
  try {
    const db = Object.fromEntries(['owner','friend','stranger','pending'].map(id => [id, env.authenticatedContext(id).firestore()]));
    const guest = env.unauthenticatedContext().firestore();
    await env.withSecurityRulesDisabled(async context => {
      const admin = context.firestore();
      await setDoc(doc(admin,'ratings/owner_cafe'), { userId:'owner', shopId:'cafe', score:4 });
      await setDoc(doc(admin,'friendConnections/friend:owner'), { sender:'friend', recipient:'owner', status:'accepted' });
      await setDoc(doc(admin,'friendConnections/owner:pending'), { sender:'owner', recipient:'pending', status:'pending' });
    });
    const ref = (actor, id='one') => doc(actor,'ratings/owner_cafe/comments/'+id);
    const payload = (authorID='friend', text='Great café!') => ({ authorID, text, createdAt:serverTimestamp() });
    await assertSucceeds(setDoc(ref(db.friend),payload()));
    await assertSucceeds(getDoc(ref(db.owner)));
    await assertSucceeds(getDocs(query(collection(db.friend,'ratings/owner_cafe/comments'), limit(50))));
    await assertFails(getDocs(collection(db.friend,'ratings/owner_cafe/comments')));
    await assertFails(getDoc(ref(db.stranger)));
    await assertFails(getDoc(ref(db.pending)));
    await assertFails(getDoc(ref(guest)));
    await assertFails(setDoc(ref(db.stranger,'bad'),payload('stranger')));
    await assertFails(setDoc(ref(db.friend,'forged'),payload('owner')));
    await assertFails(setDoc(ref(db.friend,'empty'),payload('friend',' \n\t')));
    await assertFails(setDoc(ref(db.friend,'long'),payload('friend','x'.repeat(501))));
    await assertSucceeds(setDoc(ref(db.friend,'boundary'),payload('friend','x'.repeat(500))));
    await assertSucceeds(setDoc(ref(db.friend,'unicode'),payload('friend','😀'.repeat(250))));
    await assertSucceeds(setDoc(ref(db.friend,'bmp'),payload('friend','☕'.repeat(500))));
    await assertFails(setDoc(ref(db.friend,'unicode-long'),payload('friend','😀'.repeat(251))));
    await assertFails(setDoc(ref(db.friend,'extra'),{...payload(),authorName:'Forged'}));
    await assertFails(getDocs(query(collection(db.friend,'ratings/owner_cafe/comments'), limit(51))));
    await assertFails(setDoc(ref(db.friend,'date'),{...payload(),createdAt:new Date(0)}));
    await assertFails(updateDoc(ref(db.friend),{ text:'edit' }));
    await assertFails(deleteDoc(ref(db.stranger)));
    await assertSucceeds(deleteDoc(ref(db.owner)));
    await assertSucceeds(deleteDoc(ref(db.friend,'boundary')));
    await assertFails(setDoc(doc(db.friend,'ratings/missing/comments/no'),payload()));
    await env.withSecurityRulesDisabled(c=>deleteDoc(doc(c.firestore(),'friendConnections/friend:owner')));
    await assertFails(setDoc(ref(db.friend,'removed'),payload()));
    await assertFails(getDoc(ref(db.friend)));
  } finally {
    await env.cleanup();
  }
});
