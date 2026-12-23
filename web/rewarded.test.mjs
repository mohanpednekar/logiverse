import test from 'node:test'
import assert from 'node:assert/strict'
import {createRewardedFlow} from './rewarded.js'

test('only an accepted completed ad grants once; no-fill, dismissal and late events do not',()=>{
 const requests=[],awards=[],messages=[]
 let available=true
 const show=createRewardedFlow({adBreak:o=>requests.push(o),onPause(){},onAward:c=>{awards.push(c);return 5},onCancel(){},onFinish:m=>messages.push(m)})
 assert.equal(show({cost:1,stillEligible:()=>available}),true)
 const first=requests[0]
 assert.equal(show({cost:1,stillEligible:()=>available}),false)
 first.adBreakDone({breakStatus:'noAdPreloaded'})
 first.adViewed()
 assert.deepEqual(awards,[])
 show({cost:2,stillEligible:()=>available})
 const second=requests[1]
 first.adBreakDone({breakStatus:'viewed'})
 second.beforeReward(()=>{});second.beforeAd();second.adDismissed();second.adViewed();second.adBreakDone({breakStatus:'viewed'})
 assert.deepEqual(awards,[])
 show({cost:3,stillEligible:()=>available})
 const third=requests[2]
 third.beforeReward(()=>{});third.beforeAd();third.adViewed();third.afterAd();third.adBreakDone({breakStatus:'viewed'})
 third.adBreakDone({breakStatus:'viewed'})
 assert.deepEqual(awards,[3])
 available=false
 assert.equal(show({cost:1,stillEligible:()=>available}),false)
})

test('timeout cancels once and locks placement until actual terminal callback',async()=>{
  const requests=[],messages=[]; let canceled=0,awarded=0
  const show=createRewardedFlow({adBreak:o=>requests.push(o),onPause(){},onAward:()=>{awarded++;return 5},onCancel:()=>canceled++,onFinish:(m,locked)=>messages.push([m,locked]),videoTimeoutMs:5})
  assert.equal(show({cost:1,stillEligible:()=>true}),true)
  const p=requests[0];p.beforeReward(()=>{});p.beforeAd()
  await new Promise(resolve=>setTimeout(resolve,20))
  assert.equal(canceled,1);assert.equal(messages.at(-1)[1],true)
  assert.equal(show({cost:1,stillEligible:()=>true}),false)
  p.adViewed();p.adBreakDone({breakStatus:'viewed'})
  assert.equal(awarded,0);assert.equal(canceled,1);assert.equal(messages.at(-1)[1],false)
})

test('earned callback credits immediately once, even if terminal callback is lost',async()=>{
  const requests=[],messages=[];let canceled=0,awarded=0
  const show=createRewardedFlow({adBreak:o=>requests.push(o),onPause(){},onAward:()=>{awarded++;return 5},onCancel:()=>canceled++,onFinish:(m,locked)=>messages.push([m,locked]),videoTimeoutMs:5})
  show({cost:1,stillEligible:()=>true})
  const p=requests[0];p.beforeReward(()=>{});p.beforeAd();p.adViewed();p.adViewed()
  assert.equal(awarded,1)
  await new Promise(resolve=>setTimeout(resolve,20))
  assert.equal(canceled,0);assert.equal(messages.at(-1)[1],true)
  assert.match(messages.at(-1)[0],/5 Photons credited/)
  p.adBreakDone({breakStatus:'viewed'});assert.equal(awarded,1)
  assert.equal(messages.at(-1)[1],false)
})
