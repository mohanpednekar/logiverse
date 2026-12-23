import test from 'node:test'
import assert from 'node:assert/strict'
import {createRewardedFlow} from './rewarded.js'

test('only an accepted completed ad grants once; no-fill, dismissal and late events do not',()=>{
 const requests=[],awards=[],messages=[]
 let available=true
 const show=createRewardedFlow({adBreak:o=>requests.push(o),onPause(){},onResume(){},onAward:c=>awards.push(c),onFinish:m=>messages.push(m)})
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
