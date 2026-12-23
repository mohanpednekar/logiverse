import { init } from './engine/index.js'
import { createRewardedFlow } from './rewarded.js'
import { loadPrivateH5Test } from './h5-test.js'

const $ = id => document.getElementById(id)
const saveKey = 'logiverse.web.v1'
const difficultyCosts = { beginner: 1, easy: 1, medium: 1, hard: 2, expert: 3 }
let api, saved = '', model, selected = null, pencil = false, running = false, elapsed = 0, startClock = 0, busy = false
let resumeAfterAd = false
let h5Test = null
const now = () => Date.now()/1000
function seconds() { return elapsed + (running ? (performance.now()-startClock)/1000 : 0) }
function stop() { elapsed=seconds(); running=false }
function resume() { if (!running) { startClock=performance.now(); running=true } }
function status(message) { $('status').textContent=message }
function updateClock() { const n=Math.floor(seconds()); $('clock').textContent=`${Math.floor(n/60)}:${String(n%60).padStart(2,'0')}` }
function cost() { return model?.size && !model.completed ? 1 : difficultyCosts[$('difficulty').value] ?? 1 }
function eligible() { return !!model && model.core+model.vault<cost() }
function command(type, extra={}, paint=true) {
  if (!api) return false
  try {
    const result=JSON.parse(api.sudokuCommand(saved, JSON.stringify({type,...extra,elapsed:seconds()}), now()))
    if (!result.save || typeof result.core!=='number') throw Error('Saved game or engine is invalid. Existing save retained.')
    localStorage.setItem(saveKey,result.save)
    saved=result.save; model=result
    if (type==='start'&&!result.error) { stop(); elapsed=result.elapsed; selected=null; pencil=false }
    if (result.completed) { stop(); elapsed=result.elapsed; status('Puzzle solved!') }
    else if (paint) status(result.error??'')
    if (paint) render()
    return !result.error
  } catch(e) { status(String(e.message??e)); return false }
}
function render() {
  if (!model) return
  $('core').textContent=`Core ${model.core}/${model.capacity}`; $('vault').textContent=`Vault ${model.vault}`
  $('record').textContent=`Solved ${model.solved} · Best ${model.best==null?'—':Math.round(model.best)+' s'}`
  const has=!!model.size, paused=has&&model.started&&!running&&!model.completed
  for (const o of $('difficulty').options) o.disabled=!model.unlocked.includes(o.value)
  if (!model.unlocked.includes($('difficulty').value)) $('difficulty').value='beginner'
  $('start').disabled=busy||(has&&!model.completed)
  $('difficulty').disabled=busy||(has&&!model.completed)
  $('pause').disabled=busy||!has||!model.started||model.completed
  $('pause').textContent=running?'Pause':'Resume'
  for (const id of ['undo','erase','notes','hint','check']) $(id).disabled=busy||!has||model.completed||paused||(id==='undo'&&!model.canUndo)
  $('refill').hidden=model.vault===0||model.core>=model.capacity
  $('refill').disabled=busy||$('refill').hidden
  $('ad').hidden=!eligible()||typeof h5Test!=='function'
  $('ad').disabled=busy||$('ad').hidden
  $('notes').setAttribute('aria-pressed',String(pencil))
  $('hintText').textContent=model.hint??''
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
    if (model.hintCells.includes(i)) b.classList.add('focus')
    b.disabled=busy||paused||model.completed||given
    b.onclick=()=>{selected=i;render();$('board').querySelector(`[data-cell="${i}"]`)?.focus()}
    return b
  }))
  for (const b of $('pad').children) b.disabled=busy||!has||paused||model.completed||selected===null
  updateClock()
}
function move(value) {
  if (selected===null||!model||busy||model.completed||(model.started&&!running)) return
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
  command('start',{seed,difficulty:$('difficulty').value})
}
$('pause').onclick=()=>{if(running){stop();command('tick')}else if(model.started){resume();render()}}
$('undo').onclick=()=>command('undo')
$('erase').onclick=()=>move(null)
$('notes').onclick=()=>{pencil=!pencil;render()}
$('hint').onclick=()=>command('hint')
$('check').onclick=()=>command('check')
$('refill').onclick=()=>command('refill')
document.addEventListener('keydown',e=>{
  if(e.target instanceof HTMLSelectElement || e.target instanceof HTMLInputElement || e.defaultPrevented) return
  if(/^[1-9]$/.test(e.key)){e.preventDefault();move(Number(e.key))}
  else if(e.key==='Backspace'||e.key==='Delete'){e.preventDefault();move(null)}
})
document.addEventListener('visibilitychange',()=>{if(document.hidden&&model&&running){stop();command('tick')}})
setInterval(()=>{updateClock();if(running&&model&&!busy)command('tick',{},false)},5000)
setInterval(()=>{if(model&&!running&&!busy&&!model.completed) command('view')},60000)
// A private preview can provide a test-only, already initialized H5 function.
// Production has no publisher tag, no SDK network traffic and no ad button.
const showReward=createRewardedFlow({
  adBreak: options => h5Test(options),
  onPause:()=>{resumeAfterAd=running;stop();if(model?.started)command('tick',{},false)},
  onResume:()=>{if(resumeAfterAd&&!model.completed)resume();resumeAfterAd=false},
  onAward:rewardCost=>command('adViewed',{cost:rewardCost}),
  onFinish:message=>{busy=false;render();status(message)}
})
$('ad').onclick=()=>{
  if(busy||!eligible()||typeof h5Test!=='function') return
  busy=true;render()
  if(!showReward({cost:cost(),stillEligible:eligible})){busy=false;render()}
}
try {
  saved=localStorage.getItem(saveKey)??''
  api=(await init({})).exports
  if(!command('view'))throw Error('Could not restore the local game')
  elapsed=model.elapsed
  render()
  void loadPrivateH5Test().then(provider=>{h5Test=provider;render()})
}catch(e){status(`Web preview unavailable: ${e.message}`)}
