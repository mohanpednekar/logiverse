import { init } from './engine/index.js'
import { createRewardedFlow } from './rewarded.js'
import { renderBoard, renderPad } from './boards.js'
import { loadPrivateH5Test } from './h5-test.js'

const $ = id => document.getElementById(id)
const saveKey = 'logiverse.web.v1'
const difficultyCosts = { beginner: 1, easy: 1, medium: 1, hard: 2, expert: 3 }
let api, saved = '', model, selected = null, pencil = false, running = false, elapsed = 0, startClock = 0, busy = false
let stale = false, placementLocked = false, adID = null
let brush=1
let h5Test = null, hintText = '', hintCells = []
const now = () => Date.now()/1000
const playerSeed=(crypto.getRandomValues(new BigUint64Array(1))[0]||1n).toString()
const localDay=()=>{const d=new Date();return Date.UTC(d.getFullYear(),d.getMonth(),d.getDate())/86400000}
let dailyTier=null
const dateNumber=s=>Math.floor(Date.parse(s+'T00:00:00Z')/86400000)
const region=(()=>{try{return new Intl.Locale(navigator.language).maximize().region}catch{return undefined}})()
function seconds() { return elapsed + (running ? (performance.now()-startClock)/1000 : 0) }
function stop() { elapsed=seconds(); running=false }
function resume() { if (!running) { startClock=performance.now(); running=true } }
function status(message) { $('status').textContent=message }
function updateClock() { const n=Math.floor(seconds()+(model?.undoPenalty??0)); $('clock').textContent=`${Math.floor(n/60)}:${String(n%60).padStart(2,'0')}` }
function cost() { return model?.size && !model.completed ? 1 : difficultyCosts[model?.mode==='today'?dailyTier:$('difficulty').value] ?? 1 }
function eligible() { return !!model && model.core+model.vault<cost() }
function command(type, extra={}, paint=true) {
  if (!api || stale) return false
  try {
    if ((localStorage.getItem(saveKey)??'') !== saved) {
      stale=true; stop(); render(); status('Another tab changed your save. Reload to continue.'); return false
    }
    const result=JSON.parse(api.sudokuCommand(saved, JSON.stringify({type,...extra,region,today:localDay(),playerSeed,elapsed:seconds()}), now()))
    if (!result.save || typeof result.core!=='number') throw Error('Saved game or engine is invalid. Existing save retained.')
    localStorage.setItem(saveKey,result.save)
    saved=result.save; model=result
    if (!result.error && type==='hint') { hintText=result.hint??''; hintCells=result.hintCells??[] }
    if (!result.error && ['start','startDaily','resume','leave','viewMode','set','note','paint','move','undo','check','fix'].includes(type)) {hintText='';hintCells=[]}
    if (['start','startDaily','resume','leave','viewMode'].includes(type)&&!result.error) { stop(); elapsed=result.elapsed; selected=null; pencil=false; brush=1 }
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
  if (!$('kind').options.length) for(const k of model.catalog) $('kind').add(new Option(k.name,k.id))
  $('kind').value=model.kind
  $('title').textContent=model.kindName
  $('credit').textContent=model.catalog.find(k=>k.id===model.kind)?.credit??''
  const has=!!model.size
  const active=has&&!model.completed
  const dailyOpen=model.mode==='today'&&!active
  $('modeExplore').disabled=stale||busy||active
  $('modeToday').disabled=stale||busy||active
  $('modeExplore').setAttribute('aria-pressed',String(model.mode==='explore'))
  $('modeToday').setAttribute('aria-pressed',String(model.mode==='today'))
  $('leave').hidden=!has
  $('leave').disabled=stale||busy
  $('exploreRow').hidden=model.mode==='today'
  $('dailyPanel').hidden=!dailyOpen
  $('savedList').hidden=active||!model.resume.length
  renderDaily()
  $('savedList').replaceChildren(...model.resume.map(r=>{
    const b=document.createElement('button');b.textContent=`Resume ${r.name} · ${r.difficulty}${r.day?' · '+r.day:''}`;b.disabled=stale||busy
    b.onclick=()=>command('resume',{resumeID:r.id});return b
  }))
  for(const id of ['clock','help','actions','board','pad','boardInfo']) $(id).hidden=!has && model.mode==='today'
  const paused=has&&model.started&&!running&&!model.completed
  for (const o of $('difficulty').options) o.disabled=!model.unlocked.includes(o.value)
  if (!model.unlocked.includes($('difficulty').value)) $('difficulty').value='beginner'
  $('start').disabled=stale||busy||(has&&!model.completed)
  $('kind').disabled=stale||busy||(has&&!model.completed)
  $('difficulty').disabled=stale||busy||(has&&!model.completed)
  $('pause').disabled=stale||busy||!has||!model.started||model.completed
  $('pause').textContent=running?'Pause':'Resume'
  for (const id of ['undo','erase','notes','hint','check']) $(id).disabled=stale||busy||!has||model.completed||paused||(id==='undo'&&!model.canUndo)
  $('notes').hidden=!model.usesNumberPad
  $('erase').hidden=!model.usesNumberPad
  $('check').hidden=false
  $('undo').textContent=model.nextUndoPenalty>0?`Undo +${model.nextUndoPenalty}s`:'Undo'
  $('erase').textContent=model.erasePenalties?.[selected]>0?`Erase +${model.erasePenalties[selected]}s`:'Erase'
  $('notes').setAttribute('aria-pressed',String(pencil))
  $('hintText').textContent=hintText
  // A hint already paid for on this board opens to its rule, and shows again, for free.
  $('hint').textContent=model.hintShown?'Hint · free':'Hint · 1'
  $('board').setAttribute('aria-hidden',String(paused))
  $('board').setAttribute('aria-label',model.kindName+' board')
  const blocked=stale||busy||paused||model.completed
  renderBoard($('board'),model,{selected,hintCells,blocked,onCell:choose})
  renderPad($('pad'),model,{selected,brush,pencil,blocked,onValue:move,onBrush:v=>{brush=v;render()}})
  $('boardInfo').textContent=model.movesLeft!=null?`Moves left ${model.movesLeft}`:model.magicConstant!=null?`Target sum ${model.magicConstant}`:''
  updateClock()
}
function renderDaily(){
  if($('dailyPanel').hidden||!model.daily)return
  const d=model.daily
  $('dailyDay').replaceChildren(...d.archive.map(day=>new Option(day,day)))
  if(!d.archive.includes(d.day))$('dailyDay').add(new Option(d.day,d.day))
  $('dailyDay').value=d.day
  if(!d.tiers.some(t=>t.id===dailyTier&&t.open))dailyTier=d.tiers.find(t=>t.open&&t.puzzles.some(p=>!p.completed))?.id??d.tiers.findLast(t=>t.open)?.id
  $('dailyTier').replaceChildren(...d.tiers.map(t=>{const o=new Option(t.name,t.id);o.disabled=!t.open;return o}))
  $('dailyTier').value=dailyTier
  $('dailyRewards').textContent=`Stardust ${d.stardust} · Streak ${d.streak} · Stars ${d.stars} · Nebulae ${d.nebulae} · Supernovae ${d.supernovae}`
  const tier=d.tiers.find(t=>t.id===dailyTier)
  $('dailyCards').replaceChildren(...(tier?.puzzles??[]).map(p=>{
    const parked=model.resume.find(r=>r.id===`daily|${d.day}|${p.kind}|${tier.id}`)
    const b=document.createElement('button');b.textContent=(parked?'Resume ':'')+p.name+(p.completed?' ✓':'');b.disabled=stale||busy||!tier.open
    b.onclick=()=>{if(parked){command('resume',{resumeID:parked.id});return}
      if(command('startDaily',{kind:p.kind,difficulty:tier.id})&&!localStorage.getItem(rulesSeenKey()))showRules()};return b
  }))
}
function choose(i) {
  if(model.moveBased) {
    const moves=model.legalMoves
    const direct=moves.find(m=>m.from===i&&m.to===i)
    if(!direct&&i===selected){selected=null;render();return}
    const incoming=moves.filter(m=>m.to===i)
    const target=direct??moves.find(m=>m.from===selected&&m.to===i)??(model.kind==='pegSolitaire'&&selected==null&&incoming.length===1?incoming[0]:null)
    if(target) {
      const old=model.started
      selected=null
      if(command('move',{cell:target.from,to:target.to})&&!old&&model.started&&!model.completed){resume();render()}
    } else {selected=moves.some(m=>m.from===i)?i:null;render()}
  } else if(model.usesNumberPad) {selected=i;render();$('board').querySelector(`[data-cell="${i}"]`)?.focus()}
  else {
    let value=model.entries[i]
    if(['shapeFit','mapColouring','nonogram'].includes(model.kind)) value=value===brush?null:brush
    else if(model.kind==='maze') value=value===1?null:1
    else value=value==null?1:value===1?0:null
    selected=i; move(value)
  }
}
// Pointer capture belongs to the board, not a cell that the renderer replaces.
// One completed stroke is submitted as one shared PuzzleCore paint action.
let stroke=null,suppressPointerClick=false
const paintKinds=['nonogram','maze','shapeFit']
const board=$('board')
function strokeCell(x,y){
  const b=document.elementFromPoint(x,y)?.closest('button[data-cell]')
  if(!b||!board.contains(b)||b.disabled)return null
  const i=Number(b.dataset.cell)
  return Number.isInteger(i)&&model.givens[i]==null?{i,b}:null
}
function previewStroke(x,y){
  if(!stroke)return
  const cell=strokeCell(x,y)
  if(!cell||stroke.cells.has(cell.i))return
  stroke.cells.add(cell.i);cell.b.classList.add('stroke-preview')
}
board.addEventListener('pointerdown',e=>{
  if(!model||!paintKinds.includes(model.kind)||e.button!==0||stale||busy||model.completed||(model.started&&!running))return
  const cell=strokeCell(e.clientX,e.clientY)
  if(!cell)return
  e.preventDefault()
  board.setPointerCapture(e.pointerId)
  const paint=model.kind==='maze'?1:brush
  stroke={id:e.pointerId,cells:new Set(),value:model.entries[cell.i]===paint?null:paint,startedAt:performance.now()}
  previewStroke(e.clientX,e.clientY)
})
board.addEventListener('pointermove',e=>{
  if(stroke?.id!==e.pointerId)return
  for(const p of e.getCoalescedEvents?.()??[e])previewStroke(p.clientX,p.clientY)
  previewStroke(e.clientX,e.clientY)
})
board.addEventListener('pointerup',e=>{
  if(stroke?.id!==e.pointerId)return
  previewStroke(e.clientX,e.clientY)
  const current=stroke;stroke=null
  if(board.hasPointerCapture(e.pointerId))board.releasePointerCapture(e.pointerId)
  suppressPointerClick=true;setTimeout(()=>{suppressPointerClick=false},0)
  const wasStarted=model.started
  const ok=command('paint',{cells:[...current.cells],value:current.value,gestureElapsed:(performance.now()-current.startedAt)/1000})
  if(ok&&!wasStarted&&model.started&&!model.completed){elapsed=model.elapsed;resume();render()}
})
board.addEventListener('pointercancel',e=>{if(stroke?.id===e.pointerId){stroke=null;render()}})
board.addEventListener('click',e=>{if(suppressPointerClick&&e.detail>0){e.preventDefault();e.stopImmediatePropagation();suppressPointerClick=false}},true)
function move(value) {
  if (selected===null||!model||stale||busy||model.completed||(model.started&&!running)) return
  const wasStarted=model.started
  const ok=command(model.usesNumberPad&&pencil&&value!=null?'note':'set',{cell:selected,value})
  if(ok&&!wasStarted&&model.started&&!model.completed) {resume();render()}
  if(ok&&!model.completed)$('board').querySelector(`[data-cell="${selected}"]`)?.focus()
}
$('modeExplore').onclick=()=>command('viewMode',{mode:'explore'})
$('modeToday').onclick=()=>command('viewMode',{mode:'today'})
$('leave').onclick=()=>{stop();command('leave')}
$('dailyDay').onchange=()=>{dailyTier=null;command('viewDay',{day:dateNumber($('dailyDay').value)})}
$('dailyTier').onchange=()=>{dailyTier=$('dailyTier').value;renderDaily()}
$('difficulty').onchange=render
$('kind').onchange=()=>{selected=null;brush=1;pencil=false;command('view',{kind:$('kind').value})}
$('start').onclick=()=>{
  const random=crypto.getRandomValues(new BigUint64Array(1))[0].toString()
  const seed=new URLSearchParams(location.search).get('seed')??random
  if(command('start',{seed,kind:$('kind').value,difficulty:$('difficulty').value})&&!localStorage.getItem(rulesSeenKey()))showRules()
}
$('pause').onclick=()=>{if(running){stop();command('tick')}else if(model.started){resume();render()}}
$('undo').onclick=()=>command('undo')
$('erase').onclick=()=>move(null)
$('notes').onclick=()=>{pencil=!pencil;render()}
$('hint').onclick=()=>command('hint')
// How to play: the shared rules, opened by the player or by itself on a first puzzle. Opening it
// pauses the clock, and the game stays paused until the player taps Resume (CLAUDE.md).
const rulesSeenKey=()=>`logiverse.web.rules-seen.${model.kind}`
function showRules(){
  if(!model)return
  persistPaused();render()
  $('rulesTitle').textContent=`How to play ${model.kindName}`
  $('rulesList').replaceChildren(...(model.rules??[]).map(text=>{const li=document.createElement('li');li.textContent=text;return li}))
  if(!$('rules').open)$('rules').showModal()
  localStorage.setItem(rulesSeenKey(),'1')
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
  if(!model?.usesNumberPad)return
  if(/^[1-9]$/.test(e.key)&&model.symbols.includes(Number(e.key))){e.preventDefault();move(Number(e.key))}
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
  if('serviceWorker' in navigator)void navigator.serviceWorker.register('./service-worker.js').catch(error=>console.warn('Offline shell unavailable',error))
  void loadPrivateH5Test().then(provider=>{h5Test=provider;render()})
}catch(e){status(`Web preview unavailable: ${e.message}`)}
