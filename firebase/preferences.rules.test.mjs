import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {doc,setDoc,getDoc,getDocs,collection,deleteDoc,serverTimestamp} from 'firebase/firestore';

test('coffee priorities are validated and shared only with accepted friends',async()=>{
 const env=await initializeTestEnvironment({projectId:'demo-blend-preferences',firestore:{rules:readFileSync(new URL('./firestore.rules',import.meta.url),'utf8')}});
 try{
  await env.clearFirestore();
  const alex=env.authenticatedContext('alex').firestore(), blair=env.authenticatedContext('blair').firestore(), casey=env.authenticatedContext('casey').firestore(), guest=env.unauthenticatedContext().firestore();
  const ref=db=>doc(db,'coffeePreferences','alex');
  const importance={product:5,vibe:4,service:3,seating:2,location:1};
  const valid=()=>({importance,updatedAt:serverTimestamp()});
  await env.withSecurityRulesDisabled(async ctx=>{
   await setDoc(doc(ctx.firestore(),'friendConnections','alex:blair'),{sender:'alex',recipient:'blair',status:'accepted'});
   await setDoc(doc(ctx.firestore(),'friendConnections','alex:casey'),{sender:'alex',recipient:'casey',status:'pending'});
  });
  await assertSucceeds(getDoc(ref(alex))); // Missing record means default priorities.
  await assertSucceeds(setDoc(ref(alex),valid()));
  await assertSucceeds(getDoc(ref(blair)));
  await assertFails(getDoc(ref(casey)));
  await assertFails(getDoc(ref(guest)));
  await assertFails(getDocs(collection(alex,'coffeePreferences')));
  await assertFails(setDoc(ref(blair),valid()));
  await assertFails(deleteDoc(ref(blair)));
  for(const invalid of [{...importance,product:0},{...importance,product:6},{...importance,product:2.5},{...importance,product:'5'},
                        {product:5},{...importance,extra:3}]) await assertFails(setDoc(ref(alex),{importance:invalid,updatedAt:serverTimestamp()}));
  await assertFails(setDoc(ref(alex),{...valid(),email:'private@example.test'}));
  await assertFails(setDoc(ref(alex),{importance,updatedAt:new Date(0)}));
  await assertSucceeds(setDoc(ref(alex),{importance:{...importance,product:1},updatedAt:serverTimestamp()}));
  const percentages={product:40,vibe:25,service:15,seating:10,location:10};
  await assertSucceeds(setDoc(ref(alex),{percentages,updatedAt:serverTimestamp()}));
  await assertSucceeds(getDoc(ref(blair)));
  for(const invalid of [{...percentages,product:41,vibe:24},{...percentages,product:0},{...percentages,product:85},
                        {...percentages,product:35},{...percentages,product:40.5},{product:100},{...percentages,extra:5}]) {
    await assertFails(setDoc(ref(alex),{percentages:invalid,updatedAt:serverTimestamp()}));
  }
  await assertFails(setDoc(ref(alex),{percentages,importance,updatedAt:serverTimestamp()}));
  await assertFails(setDoc(ref(alex),{percentages,updatedAt:serverTimestamp(),email:'private@example.test'}));
  await assertFails(setDoc(ref(alex),{percentages,updatedAt:new Date(0)}));
  await env.withSecurityRulesDisabled(ctx=>deleteDoc(doc(ctx.firestore(),'friendConnections','alex:blair')));
  await assertFails(getDoc(ref(blair)));
  await assertSucceeds(deleteDoc(ref(alex)));
  await assertSucceeds(getDoc(ref(alex)));
 }finally{await env.cleanup();}
});
