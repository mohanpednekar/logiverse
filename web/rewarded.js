// The caller enables only a private H5 test configuration. No live ads or purchase APIs.
// Start the placement directly in a visible user click, not after a network await.
export function createRewardedFlow({ adBreak, onPause, onResume, onAward, onFinish, timeoutMs = 15_000 }) {
  let owner
  return function show({ cost, stillEligible }) {
    if (owner || typeof adBreak !== 'function' || !stillEligible()) return false
    const token = {}
    owner = token
    let offered = false, shown = false, earned = false, dismissed = false, paused = false, timedOut = false, timer
    const current = () => owner === token
    const finish = (message, reward = false) => {
      if (!current()) return
      owner = null
      clearTimeout(timer)
      if (reward) onAward(cost)
      if (paused) onResume()
      onFinish(message)
    }
    timer = setTimeout(() => finish('No ad available.'), timeoutMs)
    try {
      adBreak({
        type: 'reward', name: 'photon-refill',
        beforeReward(showAdFn) {
          if (!current() || offered || !stillEligible()) return
          offered = true
          clearTimeout(timer)
          // Release the player UI after a watchdog, but keep the placement locked
          // until the actual terminal callback; late success cannot grant a reward.
          timer = setTimeout(() => {
            if (!current()) return
            timedOut = true
            if (paused) { paused = false; onResume() }
            onFinish('Test ad timed out. No reward.')
          }, 180_000)
          try { showAdFn() } catch { finish('No ad available.') }
        },
        beforeAd() {
          if (current() && offered && !shown && !timedOut) { shown = true; paused = true; onPause() }
        },
        adViewed() { if (current() && shown && !dismissed && !timedOut) earned = true },
        adDismissed() { if (current()) { dismissed = true; earned = false } },
        afterAd() { if (current() && paused) { paused = false; onResume() } },
        adBreakDone(info) {
          const complete = shown && earned && !dismissed && !timedOut && info?.breakStatus === 'viewed'
          finish(complete ? 'Photons credited.' : 'Ad ended. No reward.', complete)
        },
      })
    } catch { finish('No ad available.') }
    return true
  }
}
