// Isolated engineering fixture only. Sequential stale detection, not an
// atomic cross-tab protocol. Engine validates all placement history.
export function createProofStore(storage,key){
  let expectedRaw=storage.getItem(key);
  let expectedHistory=expectedRaw===null?[]:JSON.parse(expectedRaw);
  if(!Array.isArray(expectedHistory))throw Error('Invalid isolated history');
  return Object.freeze({
    get placements(){return structuredClone(expectedHistory);},
    commit(next,previous){
      if(!Array.isArray(next)||JSON.stringify(previous)!==JSON.stringify(expectedHistory)||
         storage.getItem(key)!==expectedRaw)throw Error('Stale isolated save; reload before continuing');
      const candidate=structuredClone(next),nextRaw=JSON.stringify(candidate);
      storage.setItem(key,nextRaw);
      expectedRaw=nextRaw;expectedHistory=candidate;
    }
  });
}
