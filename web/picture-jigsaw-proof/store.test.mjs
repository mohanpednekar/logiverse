import assert from 'node:assert/strict';
import test from 'node:test';
import {createProofStore} from './store.mjs';

const key='puzzall.picture-jigsaw-proof.v1.beginner';
const move={pieceID:1,cell:0,quarterTurns:0};
function memory(entries=[]){
  const data=new Map(entries);
  return {getItem:k=>data.get(k)??null,setItem:(k,v)=>{data.set(k,v);}};
}
test('only fixture key changes; histories are copied',()=>{
  const foreign='puzzall.web.v1',storage=memory([[foreign,'keep']]);
  const store=createProofStore(storage,key);
  assert.deepEqual(store.placements,[]);
  const next=[move],previous=[];
  store.commit(next,previous);
  next.push({...move,pieceID:2});
  const exposed=store.placements;exposed.length=0;
  assert.deepEqual(store.placements,[move]);
  assert.equal(storage.getItem(key),JSON.stringify([move]));
  assert.equal(storage.getItem(foreign),'keep');
  store.commit([],store.placements);
  assert.equal(storage.getItem(key),'[]');
});
test('stale sequential tab and mismatched previous cannot overwrite',()=>{
  const storage=memory(),first=createProofStore(storage,key),stale=createProofStore(storage,key);
  first.commit([move],[]);
  assert.throws(()=>stale.commit([{...move,pieceID:2}],[]),/Stale/);
  assert.throws(()=>first.commit([],[]),/Stale/);
  assert.equal(storage.getItem(key),JSON.stringify([move]));
});
test('malformed and nonarray bytes fail without rewriting',()=>{
  for(const old of ['invalid','null','{}']){
    const storage=memory([[key,old]]);
    assert.throws(()=>createProofStore(storage,key));
    assert.equal(storage.getItem(key),old);
  }
});
test('failed storage write leaves last accepted history and bytes unchanged',()=>{
  const storage=memory([[key,'[]']]);
  storage.setItem=()=>{throw Error('Quota');};
  const store=createProofStore(storage,key);
  assert.throws(()=>store.commit([move],[]),/Quota/);
  assert.deepEqual(store.placements,[]);
  assert.equal(storage.getItem(key),'[]');
});
