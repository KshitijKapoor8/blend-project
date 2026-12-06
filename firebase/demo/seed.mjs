import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {initializeTestEnvironment} from '@firebase/rules-unit-testing';
import {doc,writeBatch,Timestamp} from 'firebase/firestore';
import {cafes,people,reviews,categories,score} from './fixture.mjs';
import {enforceLocal,projectId,signIn,password} from './local.mjs';

enforceLocal();
assert.equal(reviews.length,94);
const accounts=[];
for(const person of people){const auth=await signIn(person.key,true);accounts.push({...person,uid:auth.localId,email:`${person.key}@blend.test`});}
const env=await initializeTestEnvironment({projectId,firestore:{host:'127.0.0.1',port:8288,rules:readFileSync(new URL('../firestore.rules',import.meta.url),'utf8')}});
const now=Date.now();
const lookup=Object.fromEntries(accounts.map(p=>[p.key,p]));
const commentLines=[
 'Adding this to my weekend list. Would you order the same drink again?',
 'I liked that one too. Let’s compare it with our next coffee stop.',
 'This sounds like a good place for our next catch-up.',
 'The seating score is helpful. I was looking for a place to read.',
 'I tried a smaller milk drink there and preferred it to my usual order.',
 'I care more about the coffee than the atmosphere, so this is useful.',
 'Let’s try a different order next time and compare notes.',
 'I had a similar visit. Definitely depends on what you go there for.'
];
let comments=0,likes=0;
try{
  // This clears only this script's dedicated local fixture project, including old comment subcollections.
  // Other emulator projects and real Firebase projects are never targeted.
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async context=>{
    const db=context.firestore();
    let batch=writeBatch(db),pending=0;
    const put=async(path,data)=>{batch.set(doc(db,path),data);pending++;if(pending===400){await batch.commit();batch=writeBatch(db);pending=0;}};
    for(const p of accounts){
      const profile={name:p.name,username:p.key,usernameLower:p.key};
      await put(`users/${p.uid}`,{...profile,email:p.email,bio:p.bio,photoURL:'',shopsVisitedCount:p.count,nearbyLeaderboardEnabled:true,location:'Austin, TX',radiusMiles:5});
      await put(`usernames/${p.key}`,{uid:p.uid});
      await put(`friendDirectory/${p.uid}`,profile);
      await put(`friendProfiles/${p.uid}`,{bio:p.bio,photoURL:''});
      await put(`coffeePreferences/${p.uid}`,{percentages:Object.fromEntries(categories.map((c,i)=>[c,p.preferences[i]])),updatedAt:Timestamp.fromMillis(now)});
      await put(`nearbyProfiles/${p.uid}`,{userId:p.uid,name:p.name,shopCount:p.count,lat:p.location[0],lng:p.location[1],updatedAt:Timestamp.fromMillis(now)});
    }
    for(let a=0;a<accounts.length;a++)for(let b=a+1;b<accounts.length;b++){
      const [sender,recipient]=[accounts[a],accounts[b]].sort((a,b)=>a.uid.localeCompare(b.uid));
      await put(`friendConnections/${[sender.uid,recipient.uid].sort().join(':')}`,{
        sender:sender.uid,recipient:recipient.uid,status:'accepted',
        senderProfile:{name:sender.name,username:sender.key},recipientProfile:{name:recipient.name,username:recipient.key},
        createdAt:Timestamp.fromMillis(now-100*86400000)
      });
    }
    const totals=new Map();
    for(const review of reviews){
      const person=lookup[review.person],personIndex=accounts.indexOf(person),cafe=cafes[review.cafe];
      const path=`ratings/${person.uid}_${cafe.id}`;
      const daysAgo=review.index===0?0:review.index*3+personIndex;
      const updated=now-(daysAgo*24+1+personIndex*1.25)*3600000;
      const created=updated-(review.index%4===0?14*86400000:0);
      const likedBy=accounts.filter(p=>p.uid!==person.uid).filter((p,i)=>(review.index+personIndex+i)%4!==0).slice(0,review.index%4).map(p=>p.uid);
      // Recent featured posts have activity, while many older posts have few or no likes.
      if(review.index===0) for(const other of accounts) if(other.uid!==person.uid&&!likedBy.includes(other.uid)) likedBy.push(other.uid);
      likes+=likedBy.length;
      await put(path,{userId:person.uid,shopId:cafe.id,shopName:cafe.name,shopAddress:cafe.address,
        shopLocation:{latitude:cafe.latitude,longitude:cafe.longitude},ratings:review.ratings,score:score(review.ratings),
        comment:review.note,inSummary:true,visitCount:review.index%5===0?2+(review.index%4):1,likedBy,
        createdAt:Timestamp.fromMillis(created),updatedAt:Timestamp.fromMillis(updated)});
      const total=totals.get(cafe.id)??{count:0,sums:Object.fromEntries(categories.map(c=>[c,0])),counts:Object.fromEntries(categories.map(c=>[c,0]))};
      total.count++;
      for(const c of categories){total.sums[c]+=review.ratings[c];total.counts[c]++;}
      totals.set(cafe.id,total);
      if(review.index%5===0){
        const others=accounts.filter(p=>p.uid!==person.uid);
        for(let i=0;i<(review.index===0?3:2);i++){
          await put(`${path}/comments/seed-${i+1}`,{authorID:others[i].uid,text:commentLines[(review.index+personIndex+i)%commentLines.length],createdAt:Timestamp.fromMillis(updated+(i+1)*120000)});
          comments++;
        }
      }
    }
    for(const [id,total] of totals)await put(`shops/${id}`,total);
    if(pending)await batch.commit();
  });
}finally{await env.cleanup();}
writeFileSync(new URL('./accounts.json',import.meta.url),JSON.stringify(accounts.map(({key,name,count,uid,email})=>({key,name,count,uid,email})),null,2)+'\n');
console.log(JSON.stringify({projectId,users:accounts.map(p=>({name:p.name,ratings:p.count})),cafes:cafes.length,ratings:reviews.length,likes,comments,presenter:'aarav@blend.test',password},null,2));
