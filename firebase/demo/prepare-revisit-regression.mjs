import {initializeTestEnvironment} from '@firebase/rules-unit-testing';
import {doc,setDoc,deleteDoc,Timestamp} from 'firebase/firestore';
import {enforceLocal,projectId,signIn} from './local.mjs';
enforceLocal();
const auth=await signIn('aarav');
const env=await initializeTestEnvironment({projectId,firestore:{host:'127.0.0.1',port:8288}});
try{await env.withSecurityRulesDisabled(async context=>{
 const db=context.firestore();
 for(const key of ['legacy-new','legacy-revisit','atomic']){
  const shopId='regression-'+key,ref=doc(db,'ratings',auth.localId+'_'+shopId),shop=doc(db,'shops',shopId);
  if(process.argv.includes('--cleanup')){await deleteDoc(ref);await deleteDoc(shop);continue;}
  const stars={product:3,vibe:4,service:4,seating:3,location:4};
  const created=Date.now()-172800000,updated=created+(key==='legacy-revisit'?86400000:0);
  await setDoc(ref,{userId:auth.localId,shopId,shopName:'Regression '+key,score:3.5,ratings:stars,inSummary:true,comment:'Original note',visitCount:key==='atomic'?1:4,createdAt:Timestamp.fromMillis(created),updatedAt:Timestamp.fromMillis(updated),...(key==='atomic'?{activity:'new',postedAt:Timestamp.fromMillis(updated),ratingCount:1}:{})});
  await setDoc(shop,{count:1,sums:stars,counts:{product:1,vibe:1,service:1,seating:1,location:1}});
 }
});}finally{await env.cleanup();}
console.log(process.argv.includes('--cleanup')?'Removed temporary regression records':'Prepared three temporary regression records');
