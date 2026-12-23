// Private test-only placement. Only one owner; late callbacks cannot credit.
export function createRewardedFlow({ adBreak, onPause, onAward, onCancel, onFinish, timeoutMs = 15_000, videoTimeoutMs = 180_000 }) {
  let owner
  return function show({ cost, stillEligible }) {
    if (owner || typeof adBreak !== 'function' || !stillEligible()) return false
    const token = {}
    owner = token
    let offered = false, shown = false, earned = false, dismissed = false, timedOut = false, timer, credit = null
    const current = () => owner === token
    const creditMessage = () => Number.isInteger(credit) ? (credit > 0 ? `${credit} Photons credited.` : 'Core already full.') : 'Reward could not be saved.'
    const finish = (message) => {
      if (!current()) return
      owner = null
      clearTimeout(timer)
      if (earned) message = creditMessage()
      else if (!timedOut) onCancel()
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
            if (!earned) onCancel()
            onFinish(earned ? creditMessage() + ' Close the placement or reload.' : 'Test ad timed out. No reward. Close the placement or reload.', true)
          }, videoTimeoutMs)
          try { showAdFn() } catch { finish('No ad available.') }
        },
        beforeAd() {
          if (current() && offered && !shown && !timedOut) { shown = true; onPause() }
        },
        // Google's adViewed is the earned-reward event; a lost terminal callback
        // must not forfeit a completed ad. Only the first matching view can credit.
        adViewed() {
          if (current() && shown && !dismissed && !timedOut && !earned) {
            earned = true
            credit = onAward(cost)
          }
        },
        adDismissed() { if (current()) dismissed = true },
        // Never automatically resume the player's puzzle after the provider closes.
        afterAd() {},
        adBreakDone() { finish('Ad ended. No reward.') },
      })
    } catch { finish('No ad available.') }
    return true
  }
}
