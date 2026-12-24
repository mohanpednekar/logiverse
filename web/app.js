import { init } from './engine/index.js'
import { createRewardedFlow } from './rewarded.js'
import { loadPrivateH5Test } from './h5-test.js'

const $ = id => document.getElementById(id)
const saveKey = 'logiverse.web.v1'
const difficultyCosts = { beginner: 1, easy: 1, medium: 1, hard: 2, expert: 3 }
let api, saved = '', model, selected = null, pencil = false, running = false, elapsed = 0, startClock = 0, busy = false
let stale = false, placementLocked = false, adID = null
let h5Test = null, hintText = '', hintCells = []
const now = () => Date.now()/1000
function seconds() { return elapsed + (running ? (performance.now()-startClock)/1000 : 0) }
function stop() { elapsed=seconds(); running=false }
function resume() { if (!running) { startClock=performance.now(); running=true } }
function status(message) { $('status').textContent=message }
function updateClock() { const n=Math.floor(seconds()+(model?.undoPenalty??0)); $('clock').textContent=`${Math.floor(n/60)}:${String(n%60).padStart(2,'0')}` }
function cost() { return model?.size && !model.completed ? 1 : difficultyCosts[$('difficulty').value] ?? 1 }
function eligible() { return !!model && model.core+model.vault<cost() }
function command(type, extra={}, paint=true) {
  if (!api || stale) return false
  try {
    if ((localStorage.getItem(saveKey)??'') !== saved) {
      stale=true; stop(); render(); status('Another tab changed your save. Reload to continue.'); return false
    }
    const result=JSON.parse(api.sudokuCommand(saved, JSON.stringify({type,...extra,elapsed:seconds()}), now()))
    if (!result.save || typeof result.core!=='number') throw Error('Saved game or engine is invalid. Existing save retained.')
    localStorage.setItem(saveKey,result.save)
    saved=result.save; model=result
    if (!result.error && type==='hint') { hintText=result.hint??''; hintCells=result.hintCells??[] }
    if (!result.error && ['start','set','note','undo','check','fix'].includes(type)) {hintText='';hintCells=[]}
    if (type==='start'&&!result.error) { stop(); elapsed=result.elapsed; selected=null; pencil=false }
    if (result.completed) { stop(); elapsed=result.elapsed }
    if (paint) { status(result.error??(result.completed?'Puzzle solved!':'')); render() }
    else renderHUD()
    return !result.error
  } catch(e) { status(String(e.message??e)); return false }
}
function renderHUD() {
  if (!model) return
  $('core').textContent=`Core ${model.core}/${model.capacity}`; $('vault').textContent=`Vault ${model.vault}`
  $('record').textContent=`Solved ${model.solved} · Best ${model.best==null?'—':Math.round(model.best)+' s'}`
  $('refill').hidden=model.vault===0||model.core>=model.capacity
  $('refill').disabled=stale||busy||$('refill').hidden
  $('ad').hidden=!eligible()||typeof h5Test!=='function'
  $('ad').disabled=stale||busy||placementLocked||$('ad').hidden
  $('ad').textContent=placementLocked?'Waiting for ad to close…':'Watch a test ad · 5 Photons'
}
function render() {
  if (!model) return
  renderHUD()
  const has=!!model.size, paused=has&&model.started&&!running&&!model.completed
  for (const o of $('difficulty').options) o.disabled=!model.unlocked.includes(o.value)
  if (!model.unlocked.includes($('difficulty').value)) $('difficulty').value='beginner'
  $('start').disabled=stale||busy||(has&&!model.completed)
  $('difficulty').disabled=stale||busy||(has&&!model.completed)
  $('pause').disabled=stale||busy||!has||!model.started||model.completed
  $('pause').textContent=running?'Pause':'Resume'
  for (const id of ['undo','erase','notes','hint','check']) $(id).disabled=stale||busy||!has||model.completed||paused||(id==='undo'&&!model.canUndo)
  $('undo').textContent=model.nextUndoPenalty>0?`Undo +${model.nextUndoPenalty}s`:'Undo'
  $('erase').textContent=model.erasePenalties?.[selected]>0?`Erase +${model.erasePenalties[selected]}s`:'Erase'
  $('notes').setAttribute('aria-pressed',String(pencil))
  $('hintText').textContent=hintText
  // A hint already paid for on this board opens to its rule, and shows again, for free.
  $('hint').textContent=model.hintShown?'Hint · free':'Hint · 1'
  $('board').setAttribute('aria-hidden',String(paused))
  $('board').replaceChildren(...model.entries.map((value,i)=>{
    const b=document.createElement('button'), given=model.givens[i]!=null
    b.type='button'; b.dataset.cell=String(i)
    b.setAttribute('aria-label',`Row ${Math.floor(i/9)+1}, column ${i%9+1}, ${given?'given ':''}${value??'empty'}`)
    b.textContent=value??(model.notes[i]?.length?model.notes[i].join(' '):'')
    if (value==null&&model.notes[i]?.length) b.classList.add('pencil')
    if (given) b.classList.add('given')
    if (selected===i) b.classList.add('selected')
    if (model.conflicts.includes(i)) b.classList.add('conflict')
    if (hintCells.includes(i)) b.classList.add('focus')
    b.disabled=stale||busy||paused||model.completed||given
    b.onclick=()=>{selected=i;render();$('board').querySelector(`[data-cell="${i}"]`)?.focus()}
    return b
  }))
  for (const b of $('pad').children) b.disabled=stale||busy||!has||paused||model.completed||selected===null
  updateClock()
}
function move(value) {
  if (selected===null||!model||stale||busy||model.completed||(model.started&&!running)) return
  const wasStarted=model.started
  const ok=command(pencil&&value!=null?'note':'set',{cell:selected,value})
  if(ok&&!wasStarted&&model.started&&!model.completed) {resume();render()}
  if(ok&&!model.completed)$('board').querySelector(`[data-cell="${selected}"]`)?.focus()
}
for (let n=1;n<=9;n++) {const b=document.createElement('button');b.type='button';b.textContent=String(n);b.setAttribute('aria-label',`Enter ${n}`);b.onclick=()=>move(n);$('pad').append(b)}
$('difficulty').onchange=render
$('start').onclick=()=>{
  const random=crypto.getRandomValues(new BigUint64Array(1))[0].toString()
  const seed=new URLSearchParams(location.search).get('seed')??random
  if(command('start',{seed,difficulty:$('difficulty').value})&&!localStorage.getItem(rulesSeenKey))showRules()
}
$('pause').onclick=()=>{if(running){stop();command('tick')}else if(model.started){resume();render()}}
$('undo').onclick=()=>command('undo')
$('erase').onclick=()=>move(null)
$('notes').onclick=()=>{pencil=!pencil;render()}
$('hint').onclick=()=>command('hint')
// How to play: the shared rules, opened by the player or by itself on a first puzzle. Opening it
// pauses the clock, and the game stays paused until the player taps Resume (CLAUDE.md).
const rulesSeenKey='logiverse.web.rules-seen.sudoku'
function showRules(){
  if(!model)return
  persistPaused();render()
  $('rulesList').replaceChildren(...(model.rules??[]).map(text=>{const li=document.createElement('li');li.textContent=text;return li}))
  if(!$('rules').open)$('rules').showModal()
  localStorage.setItem(rulesSeenKey,'1')
}
$('rulesButton').onclick=showRules
$('rulesClose').onclick=()=>$('rules').close()
$('check').onclick=()=>{
  // Check only reports. Taking the mistakes out is the player's choice.
  if (!command('check')||!model.checkCount) return
  const what=model.checkCount===1?'1 mistake':`${model.checkCount} mistakes`
  const cost=model.checkSeconds?`adds ${model.checkSeconds}s`:'adds no time'
  if (confirm(`${what}. Undoing ${model.checkCount===1?'it':'them'} ${cost}. Undo?`)) command('fix')
}
$('refill').onclick=()=>command('refill')
document.addEventListener('keydown',e=>{
  // How to play holds the game: no board edits behind it.
  if($('rules').open || e.target instanceof HTMLSelectElement || e.target instanceof HTMLInputElement || e.defaultPrevented) return
  if(/^[1-9]$/.test(e.key)){e.preventDefault();move(Number(e.key))}
  else if(e.key==='Backspace'||e.key==='Delete'){e.preventDefault();move(null)}
})
function persistPaused() { if(model&&running&&!stale){stop();command('tick')} }
document.addEventListener('visibilitychange',()=>{if(document.hidden)persistPaused()})
window.addEventListener('pagehide',persistPaused)
window.addEventListener('storage',e=>{
  if(e.key===saveKey&&e.newValue!==saved){stale=true;stop();render();status('Another tab changed your save. Reload to continue.')}
})
setInterval(updateClock,1000)
setInterval(()=>{if(running&&model&&!busy&&!stale)command('tick',{},false)},5000)
setInterval(()=>{if(model&&!running&&!busy&&!stale)command('view',{},false)},60000)
// A private preview can provide a test-only, already initialized H5 function.
// Production has no publisher tag, no SDK network traffic and no ad button.
const showReward=createRewardedFlow({
  adBreak: options => h5Test(options),
  onPause:()=>{stop();if(model?.started&&!model.completed)command('tick',{},false)},
  onAward:()=> {
    if(!command('adViewed',{adID},false))return null
    return model.adCredit
  },
  onCancel:()=> { if(adID)command('adCancel',{adID},false) },
  onFinish:(message,locked=false)=>{busy=false;placementLocked=locked;if(!locked)adID=null;render();if(!stale)status(message)}
})
$('ad').onclick=()=>{
  if(stale||busy||placementLocked||!eligible()||typeof h5Test!=='function') return
  const requestCost=cost()
  adID=crypto.randomUUID()
  if(!command('adAuthorize',{cost:requestCost,adID},false)){adID=null;render();return}
  busy=true;render()
  if(!showReward({cost:requestCost,stillEligible:()=>!stale})){
    command('adCancel',{adID},false);adID=null;busy=false;render()
  }
}
try {
  saved=localStorage.getItem(saveKey)??''
  api=(await init({getImports:()=>({})})).exports
  if(!command('adReset'))throw Error('Could not restore the local game')
  elapsed=model.elapsed
  render()
  void loadPrivateH5Test().then(provider=>{h5Test=provider;render()})
}catch(e){status(`Web preview unavailable: ${e.message}`)}
