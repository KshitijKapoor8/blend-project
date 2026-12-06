import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {initializeTestEnvironment,assertFails} from '@firebase/rules-unit-testing';
import {collection,query,where,getDocs,getDoc,doc,updateDoc,arrayUnion,arrayRemove,setDoc,deleteDoc,serverTimestamp,limit} from 'firebase/firestore';
import {cafes,people,reviews,categories,score} from './fixture.mjs';
import {enforceLocal,projectId,signIn} from './local.mjs';
enforceLocal();
const accounts=[];
for(const p of people)accounts.push({...p,uid:(await signIn(p.key)).localId});
const env=await initializeTestEnvironment({projectId,firestore:{host:'127.0.0.1',port:8288}});
try{
  await env.withSecurityRulesDisabled(async context=>{
    const db=context.firestore();
    const users=await getDocs(collection(db,"users"));
    assert.equal(users.size,4);
    assert.deepEqual(users.docs.map(d=>d.data().name).sort(),people.map(p=>p.name).sort());
    assert.equal((await getDocs(collection(db,"ratings"))).size,94);
    assert.equal((await getDocs(collection(db,"friendConnections"))).size,6);
    assert.equal((await getDocs(collection(db,"friendDirectory"))).size,4);
  });
  const expected=new Map();
  const report=[];
  for(const p of accounts){
    const db=env.authenticatedContext(p.uid).firestore();
    const result=await getDocs(query(collection(db,'ratings'),where('userId','==',p.uid)));
    assert.equal(result.size,p.count);
    assert.equal(new Set(result.docs.map(d=>d.data().shopId)).size,p.count);
    const profile=(await getDoc(doc(db,'users',p.uid))).data();assert.equal(profile.name,p.name);assert.equal(profile.shopsVisitedCount,p.count);
    const prefs=(await getDoc(doc(db,'coffeePreferences',p.uid))).data().percentages;
    assert.deepEqual(prefs,Object.fromEntries(categories.map((c,i)=>[c,p.preferences[i]])));
    const nearby=(await getDoc(doc(db,'nearbyProfiles',p.uid))).data();assert.equal(nearby.shopCount,p.count);
    const scores=[];
    for(const r of result.docs){const d=r.data();assert.equal(d.inSummary,true);assert.equal(d.score,score(d.ratings));scores.push(d.score);
      const t=expected.get(d.shopId)??{count:0,sums:Object.fromEntries(categories.map(c=>[c,0])),counts:Object.fromEntries(categories.map(c=>[c,0]))};
      t.count++;for(const c of categories){t.sums[c]+=d.ratings[c];t.counts[c]++;}expected.set(d.shopId,t);
    }
    for(const other of accounts.filter(a=>a.uid!==p.uid)){
      assert.equal((await getDocs(query(collection(db,'ratings'),where('userId','==',other.uid)))).size,other.count);
      assert.ok((await getDoc(doc(db,'coffeePreferences',other.uid))).exists());
    }
    assert.equal((await getDocs(query(collection(db,'friendConnections'),where('sender','==',p.uid)))).size+(await getDocs(query(collection(db,'friendConnections'),where('recipient','==',p.uid)))).size,3);
    report.push({name:p.name,ratings:result.size,scoreRange:[Math.min(...scores),Math.max(...scores)]});
  }
  const viewer=accounts.find(p=>p.key==='aarav'),friend=accounts.find(p=>p.key==='karnika');
  const db=env.authenticatedContext(viewer.uid).firestore();
  for(const [id,total] of expected)assert.deepEqual((await getDoc(doc(db,'shops',id))).data(),total);
  assert.equal(expected.size,40);
  assert.equal((await getDocs(query(collection(db,'nearbyProfiles'),where('lat','>=',30.1),where('lat','<=',30.4),limit(100)))).size,4);
  const target=doc(db,`ratings/${friend.uid}_${cafes[8].id}`),before=(await getDoc(target)).data().likedBy;
  try{await updateDoc(target,{likedBy:arrayRemove(viewer.uid)});await updateDoc(target,{likedBy:arrayUnion(viewer.uid)});assert.ok((await getDoc(target)).data().likedBy.includes(viewer.uid));}
  finally{await updateDoc(target,{likedBy:before});}
  const thread=collection(target,'comments');assert.equal((await getDocs(query(thread,limit(50)))).size,3);
  const temp=doc(thread,'verification-only');
  try{await setDoc(temp,{authorID:viewer.uid,text:'Checking the comment flow before our presentation.',createdAt:serverTimestamp()});assert.ok((await getDoc(temp)).exists());}
  finally{await deleteDoc(temp);}
  const stranger=env.authenticatedContext('not-in-presentation').firestore();
  await assertFails(getDocs(query(collection(stranger,'ratings'),where('userId','==',friend.uid))));
  await assertFails(getDoc(doc(stranger,'coffeePreferences',friend.uid)));
  const snapshot={users:report,cafes:40,ratings:94,friendships:6,nearbyMembers:4,sharedCafeCounts:Object.fromEntries(accounts.filter(p=>p.uid!==viewer.uid).map(p=>[p.name,reviews.filter(r=>r.person===p.key).filter(r=>reviews.some(v=>v.person==='aarav'&&v.cafe===r.cafe)).length])),verified:['real authenticated reads','all 40 community summaries','like/unlike round trip','comment post/delete round trip','unrelated user privacy']};
  writeFileSync(new URL('./verification.json',import.meta.url),JSON.stringify(snapshot,null,2)+'\n');console.log(JSON.stringify(snapshot,null,2));
}finally{await env.cleanup();}
