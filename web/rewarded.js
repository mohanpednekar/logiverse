// Private test-only placement. Only one owner; late callbacks cannot credit.
export function createRewardedFlow({ adBreak, onPause, onAward, onCancel, onFinish, timeoutMs = 15_000, videoTimeoutMs = 180_000 }) {
  let owner
  return function show({ cost, stillEligible }) {
    if (owner || typeof adBreak !== 'function' || !stillEligible()) return false
    const token = {}
    owner = token
    let offered = false, shown = false, earned = false, dismissed = false, timedOut = false, timer
    const current = () => owner === token
    const finish = (message, reward = false) => {
      if (!current()) return
      owner = null
      clearTimeout(timer)
      if (reward) {
        const credited = onAward(cost)
        message = Number.isInteger(credited) ? (credited > 0 ? `${credited} Photons credited.` : 'Core already full.') : 'Reward could not be saved.'
      } else if (!timedOut) onCancel()
      onFinish(message, false)
    }
    timer = setTimeout(() => finish('No ad available.'), timeoutMs)
    try {
      adBreak({
        type: 'reward', name: 'photon-refill',
        beforeReward(showAdFn) {
          if (!current() || offered || !stillEligible()) return
          offered = true
          clearTimeout(timer)
          timer = setTimeout(() => {
            if (!current()) return
            timedOut = true
            onCancel()
            onFinish('Test ad timed out. No reward. Close the placement or reload.', true)
          }, videoTimeoutMs)
          try { showAdFn() } catch { finish('No ad available.') }
        },
        beforeAd() {
          if (current() && offered && !shown && !timedOut) { shown = true; onPause() }
        },
        adViewed() { if (current() && shown && !dismissed && !timedOut) earned = true },
        adDismissed() { if (current()) { dismissed = true; earned = false } },
        // Never automatically resume the player's puzzle after the provider closes.
        afterAd() {},
        adBreakDone(info) {
          const complete = shown && earned && !dismissed && !timedOut && info?.breakStatus === 'viewed'
          finish('Ad ended. No reward.', complete)
        },
      })
    } catch { finish('No ad available.') }
    return true
  }
}
