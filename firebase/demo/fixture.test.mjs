import {test} from 'node:test';
import assert from 'node:assert/strict';
import {cafes,people,reviews,categories,score} from './fixture.mjs';
import {enforceLocal} from './local.mjs';

test('presentation fixture has real café identities and varied, internally consistent reviews',()=>{
  assert.equal(cafes.length,40);
  assert.equal(new Set(cafes.map(c=>c.id)).size,40);
  assert.equal(reviews.length,94);
  assert.equal(new Set(reviews.map(r=>r.note)).size,94);
  assert.equal(new Set(reviews.map(r=>r.cafe)).size,40);
  for(const p of people) {
    const own=reviews.filter(r=>r.person===p.key);
    assert.equal(own.length,p.count);
    assert.equal(new Set(own.map(r=>r.cafe)).size,p.count);
    assert.equal(p.preferences.reduce((a,b)=>a+b),100);
    assert.ok(p.preferences.every(n=>n>=5&&n%5===0));
    assert.ok(!/demo/i.test(p.name));
    assert.ok(new Set(own.map(r=>score(r.ratings))).size>=8);
  }
  for(const r of reviews){
    assert.ok(cafes[r.cafe]);
    assert.ok(categories.every(c=>Number.isInteger(r.ratings[c])&&r.ratings[c]>=1&&r.ratings[c]<=5));
    assert.ok(r.note.length>50&&r.note.length<=500);
  }
  const scores=reviews.map(r=>score(r.ratings));
  assert.ok(Math.min(...scores)<2);
  assert.ok(Math.max(...scores)>4.8);
  assert.ok(new Set(scores.map(s=>s.toFixed(1))).size>=15);
  for(const friend of people.filter(p=>p.key!=='aarav')){
    const own=new Set(reviews.filter(r=>r.person==='aarav').map(r=>r.cafe));
    const other=new Set(reviews.filter(r=>r.person===friend.key).map(r=>r.cafe));
    assert.ok([...own].filter(c=>other.has(c)).length>=8);
    assert.ok([...other].some(c=>!own.has(c)));
  }
});

test('seed refuses production or remote emulator environment overrides',()=>{
  const old=process.env.GCLOUD_PROJECT;
  try{process.env.GCLOUD_PROJECT='production';assert.throws(enforceLocal,/only supports/);}
  finally{if(old===undefined)delete process.env.GCLOUD_PROJECT;else process.env.GCLOUD_PROJECT=old;}
});
