import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {collection,doc,setDoc,updateDoc,deleteDoc,getDoc,getDocs,query,where,limit,writeBatch,serverTimestamp} from 'firebase/firestore';

test('nearby participation is explicit, removable, private by default, and validated', async()=>{
 const env=await initializeTestEnvironment({projectId:'demo-blend-nearby',firestore:{rules:readFileSync(new URL('./firestore.rules',import.meta.url),'utf8')}});
 try {
  await env.clearFirestore();
  const alex=env.authenticatedContext('alex').firestore(), blair=env.authenticatedContext('blair').firestore(), guest=env.unauthenticatedContext().firestore();
  const profile=db=>doc(db,'nearbyProfiles','alex');
  const user=db=>doc(db,'users','alex');
  const record=()=>({userId:'alex',name:'Alex',shopCount:2,lat:30.26,lng:-97.75,updatedAt:serverTimestamp()});
  await assertSucceeds(setDoc(user(alex),{name:'Alex'}));
  await assertFails(setDoc(profile(alex),record())); // Default is not participating.
  const join=writeBatch(alex);
  join.update(user(alex),{nearbyLeaderboardEnabled:true}); join.set(profile(alex),record());
  await assertSucceeds(join.commit());
  await assertSucceeds(getDoc(profile(blair)));
  await assertFails(getDoc(profile(guest)));
  await assertSucceeds(getDocs(query(collection(blair,'nearbyProfiles'),where('lat','>=',30),where('lat','<=',31),limit(100))));
  await assertFails(getDocs(collection(blair,'nearbyProfiles')));
  await assertFails(getDocs(query(collection(blair,'nearbyProfiles'),limit(101))));
  await assertFails(setDoc(profile(blair),record()));
  await assertFails(deleteDoc(profile(blair)));
  for(const extra of [{areaKey:'900 barton springs road'},{address:'900 Barton Springs'},{email:'a@example.test'},
                      {lat:30.2589},{lng:-97.7562},{lat:91},{lng:-181},{shopCount:-1},{shopCount:1.5},
                      {name:'Blair'},{userId:'blair'},{updatedAt:new Date(0)}]) {
    await assertFails(setDoc(profile(alex),{...record(),...extra}));
  }
  await assertSucceeds(setDoc(profile(alex),{...record(),shopCount:3}));
  await assertFails(updateDoc(user(alex),{nearbyLeaderboardEnabled:false})); // Can't leave a published record behind.
  await assertFails(deleteDoc(user(alex)));
  const leave=writeBatch(alex);
  leave.update(user(alex),{nearbyLeaderboardEnabled:false}); leave.delete(profile(alex));
  await assertSucceeds(leave.commit());
  if((await getDoc(profile(blair))).exists()) throw Error('Opt-out did not remove public profile');
  await assertFails(setDoc(profile(alex),record())); // An in-flight stale refresh cannot republish after leaving.
 } finally {await env.cleanup();}
});
