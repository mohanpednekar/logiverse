import { test, expect } from '@playwright/test'
import { readFileSync, writeFileSync } from 'node:fs'

test('shared WASM engine and resources', async ({ page })=>{
  await page.goto('/')
  const result=await page.evaluate(async()=>{
    const {init}=await import('/engine/index.js')
    return JSON.parse((await init({getImports:()=>({})})).exports.webEngineSmoke())
  })
  expect(result.valid).toBe('true')
  expect(result.size).toBe('9')
  expect(result.kindCount).toBe('23')
  expect(Number(result.packCount)).toBeGreaterThan(0)
  expect(result.id).toBe('sudoku-beginner-42')
})
function solve(board) {
  const open=board.indexOf(0); if(open<0)return true
  const r=Math.floor(open/9), c=open%9
  for(let n=1;n<=9;n++){
    let ok=true
    for(let i=0;i<9;i++){
      if(board[r*9+i]===n||board[i*9+c]===n||board[(Math.floor(r/3)*3+Math.floor(i/3))*9+Math.floor(c/3)*3+(i%3)]===n){ok=false;break}
    }
    if(ok){board[open]=n;if(solve(board))return true;board[open]=0}
  }
  return false
}
test('real seeded board, local balance, difficulty progression and reload',async({page})=>{
  await page.goto('/?seed=42')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 10/10')
  await expect(page.getByRole('option',{name:'Solar'})).toBeDisabled()
  await expect(page.getByRole('button',{name:/Watch a test ad/})).toHaveCount(0)
  await page.getByRole('button',{name:'New puzzle'}).click()
  await page.getByRole('button',{name:'Got it'}).click()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
  const cells=page.getByRole('button',{name:/^Row \d+, column \d+, /})
  await expect(cells).toHaveCount(81)
  const labels=await cells.evaluateAll(nodes=>nodes.map(n=>n.getAttribute('aria-label')))
  const grid=labels.map(l=>Number(l.match(/given (\d+)$/)?.[1]??0)), solution=[...grid]
  expect(solve(solution)).toBe(true)
  const blanks=grid.map((n,i)=>n===0?i:-1).filter(i=>i>=0)
  expect(blanks.length).toBeGreaterThan(0)
  const enter=async i=>{
    await page.getByRole('button',{name:`Row ${Math.floor(i/9)+1}, column ${i%9+1}, empty`,exact:true}).click()
    await page.getByRole('button',{name:`Enter ${solution[i]}`,exact:true}).click()
  }
  await enter(blanks[0])
  await page.reload()
  await expect(page.getByRole('button',{name:'Resume'})).toBeEnabled({timeout:30000})
  await page.getByRole('button',{name:'Resume'}).click()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
  for(const i of blanks.slice(1))await enter(i)
  await expect(page.locator('#status')).toHaveText('Puzzle solved!')
  await expect(page.locator('#record')).toContainText('Solved 1')
  await expect(page.getByRole('option',{name:'Solar'})).toBeEnabled()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
})

test('explicit test ad dismissal and completion, actual local balance, paused board',async({page})=>{
  // Only the provider is mocked. Real shared engine, normal board/actions and actual save.
  await page.clock.install()
  await page.route('**/?seed=43',async route=>{
    const response=await route.fetch()
    const body=(await response.text()).replace('<head>','<head><meta name="logiverse-h5-test-publisher" content="ca-pub-0000000000000000">')
    await route.fulfill({response,body})
  })
  await page.route('https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?*',route=>route.fulfill({contentType:'application/javascript',body:`
    const old=window.adsbygoogle;
    window.adsbygoogle={push(options){
      if(options.onReady){options.onReady();return}
      options.beforeReward(()=>{options.beforeAd();window.testPlacement=options})
    }};
    old.forEach(item=>window.adsbygoogle.push(item));
  `}))
  await page.goto('/?seed=43')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await page.getByRole('button',{name:'New puzzle'}).click()
  await page.getByRole('button',{name:'Got it'}).click()
  const cell=page.getByRole('button',{name:/^Row \d+, column \d+, empty$/}).first()
  await cell.click()
  await page.getByRole('button',{name:'Enter 1',exact:true}).click()
  for(let i=0;i<9;i++) await page.getByRole('button',{name:'Check · 1',exact:true}).click()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 0/10')
  const ad=page.getByRole('button',{name:/Watch a test ad/})
  await expect(ad).toBeEnabled()
  await ad.click()
  await page.evaluate(()=>{window.testPlacement.adDismissed();window.testPlacement.afterAd();window.testPlacement.adBreakDone({breakStatus:'dismissed'})})
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 0/10')
  await expect(page.getByRole('button',{name:'Resume'})).toBeEnabled()
  await ad.click()
  // Advance only wall time, so a legitimate natural refill happens while the ad is open.
  await page.clock.setSystemTime(new Date((await page.evaluate(()=>Date.now()))+3600000))
  await page.evaluate(()=>{window.testPlacement.adViewed();window.testPlacement.afterAd();window.testPlacement.adBreakDone({breakStatus:'viewed'});window.testPlacement.adBreakDone({breakStatus:'viewed'})})
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 6/10')
  await expect(page.getByRole('button',{name:'Resume'})).toBeEnabled()
  await expect(page.locator('#status')).toHaveText('5 Photons credited.')
  await page.reload()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 6/10',{timeout:30000})
  await expect(page.getByRole('button',{name:'Resume'})).toBeEnabled()
})

test('purchased hint remains visible across HUD ticks and selection',async({page})=>{
  await page.clock.install()
  await page.goto('/?seed=42')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await page.getByRole('button',{name:'New puzzle'}).click()
  await page.getByRole('button',{name:'Got it'}).click()
  await page.getByRole('button',{name:/^Row \d+, column \d+, empty$/}).first().click()
  await page.getByRole('button',{name:'Enter 1',exact:true}).click()
  await page.getByRole('button',{name:'Hint · 1',exact:true}).click()
  await expect(page.locator('#hintText')).not.toBeEmpty()
  const hint=await page.locator('#hintText').innerText()
  await page.clock.fastForward(6000)
  await page.getByRole('button',{name:/^Row \d+, column \d+, empty$/}).first().click()
  await expect(page.locator('#hintText')).toHaveText(hint)
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 8/10')
})

test('How to play opens on the first puzzle and reopens from above the board',async({page})=>{
  await page.goto('/?seed=42')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await page.getByRole('button',{name:'New puzzle'}).click()
  const rules=page.getByRole('dialog',{name:'How to play Sudoku'})
  await expect(rules).toBeVisible()
  await expect(rules).toContainText('Each row, column and 3×3 box contains every digit exactly once.')
  await page.getByRole('button',{name:'Got it'}).click()
  await expect(rules).toBeHidden()
  // Hint and Check sit above the board; the free play controls stay below it.
  const boardTop=(await page.locator('#board').boundingBox()).y
  for(const name of ['How to play',/^Hint/,/^Check/]) expect((await page.getByRole('button',{name}).boundingBox()).y).toBeLessThan(boardTop)
  for(const name of ['Undo','Erase','Notes']) expect((await page.getByRole('button',{name,exact:true}).boundingBox()).y).toBeGreaterThan(boardTop)
  // Number keys do nothing to the board while How to play is open.
  const empty=page.getByRole('button',{name:/^Row \d+, column \d+, empty$/})
  const blanks=await empty.count()
  await empty.first().click()
  await page.getByRole('button',{name:'How to play'}).click()
  await expect(rules).toBeVisible()
  await page.keyboard.press('5')
  await page.getByRole('button',{name:'Got it'}).click()
  await expect(empty).toHaveCount(blanks)
  await expect(page.locator('#clock')).toHaveText('0:00')
  await page.reload()
  await expect(page.getByRole('button',{name:'How to play'})).toBeEnabled({timeout:30000})
  await expect(rules).toBeHidden()
})

test('a paid hint opens to its rule for free on the same board',async({page})=>{
  await page.goto('/?seed=42')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await page.getByRole('button',{name:'New puzzle'}).click()
  await page.getByRole('button',{name:'Got it'}).click()
  await page.getByRole('button',{name:/^Row \d+, column \d+, empty$/}).first().click()
  await page.getByRole('button',{name:'Enter 1',exact:true}).click()
  await page.getByRole('button',{name:'Hint · 1',exact:true}).click()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 8/10')
  const look=await page.locator('#hintText').innerText()
  expect(look).not.toBe('')
  await page.getByRole('button',{name:'Hint · free',exact:true}).click()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 8/10')
  await expect(page.locator('#hintText')).not.toHaveText(look)
  const rule=await page.locator('#hintText').innerText()
  await page.getByRole('button',{name:'Hint · free',exact:true}).click()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 8/10')
  await expect(page.locator('#hintText')).toHaveText(rule)
})

test('Only earlier entries cost time to undo, and the level carries over a new move',async({page})=>{
  await page.goto('/?seed=42')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await page.getByRole('button',{name:'New puzzle'}).click()
  await page.getByRole('button',{name:'Got it'}).click()
  const empties=page.getByRole('button',{name:/^Row \d+, column \d+, empty$/})
  const labels=[]
  for (const i of [0,1,2]) labels.push(await empties.nth(i).getAttribute('aria-label'))
  const fill=async(label)=>{await page.getByRole('button',{name:label,exact:true}).click();await page.getByRole('button',{name:'Enter 1',exact:true}).click()}
  for (const label of labels) await fill(label)
  await page.getByRole('button',{name:'Undo',exact:true}).click()
  await page.getByRole('button',{name:'Undo +1s',exact:true}).click()
  await expect(page.getByRole('button',{name:'Undo +2s',exact:true})).toBeEnabled()
  await page.reload()
  await expect(page.getByRole('button',{name:'Resume'})).toBeEnabled({timeout:30000})
  await page.getByRole('button',{name:'Resume'}).click()
  await expect(page.getByRole('button',{name:'Undo +2s',exact:true})).toBeEnabled()
  await fill(labels[1])
  await page.getByRole('button',{name:'Undo',exact:true}).click()
  await expect(page.getByRole('button',{name:'Undo +2s',exact:true})).toBeEnabled()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
})

test.use({actionTimeout:10_000})
const families=['sudoku','futoshiki','takuzu','nonogram','latinSquare','magicSquare','maze','pegSolitaire','shapeFit','sowing','queens','mapColouring','knightsTour','storehouseSowing','towerOfHanoi','waterJugs','skyscrapers','kropki','jigsawSudoku','sumCages','cageMath','lightUp','loneNumbers']
for(const kind of families) test('playable family: '+kind,async({page},testInfo)=>{
  test.setTimeout(35_000)
  await page.goto('/?seed=42')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  const chooser=page.getByRole('combobox',{name:'Puzzle',exact:true})
  await expect(chooser).toBeEnabled()
  await chooser.selectOption(kind)
  await expect(chooser).toHaveValue(kind)
  await page.getByRole('button',{name:'New puzzle'}).click()
  await page.getByRole('button',{name:'Got it'}).click()
  const board=page.locator('#board')
  await expect(board).toHaveAttribute('data-kind',kind)
  await page.screenshot({path:testInfo.outputPath(kind+'.png'),fullPage:true})
  const cells=board.getByRole('button')
  const before=await cells.allTextContents()
  const enabled=board.locator('button:enabled')
  await expect(enabled.first()).toBeVisible()
  await enabled.first().click()
  if(['pegSolitaire','towerOfHanoi','waterJugs'].includes(kind)){
    if(!await page.getByRole('button',{name:/^Undo/}).isEnabled())await board.locator('button.destination:enabled').first().click()
  } else if(['sudoku','futoshiki','latinSquare','magicSquare','knightsTour','skyscrapers','kropki','jigsawSudoku','sumCages','cageMath'].includes(kind)) {
    await page.getByRole('button',{name:'Enter 1',exact:true}).click()
  }
  await expect(page.getByRole('button',{name:/^Undo/})).toBeEnabled()
  await page.getByRole('button',{name:/^Undo/}).click()
  expect(await cells.allTextContents()).toEqual(before)
  await page.reload()
  await expect(board).toHaveAttribute('data-kind',kind,{timeout:30000})
  await expect(page.getByRole('button',{name:'Resume'})).toBeEnabled()
  await page.getByRole('button',{name:'Resume'}).click()
  expect(await cells.allTextContents()).toEqual(before)
})

test.describe('Japanese region names',()=>{
  test.use({locale:'ja-JP'})
  test('native clearance naming is applied before selecting a board',async({page})=>{
    await page.goto('/')
    await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
    await expect(page.getByRole('heading',{name:'Number Place'})).toBeVisible()
    await expect(page.getByLabel('Puzzle',{exact:true})).toHaveValue('sudoku')
    await expect(page.getByRole('option',{name:'Number Place',exact:true})).toBeAttached()
    await expect(page.getByRole('option',{name:'Jigsaw Number Place',exact:true})).toBeAttached()
    await page.getByRole('button',{name:'New puzzle'}).click()
    await expect(page.getByRole('dialog',{name:'How to play Number Place',exact:true})).toBeVisible()
  })
})

test('water jugs: solve from visible amounts, target and capacities',async({page})=>{
  await page.goto('/?seed=42')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await page.getByRole('combobox',{name:'Puzzle',exact:true}).selectOption('waterJugs')
  await page.getByRole('button',{name:'New puzzle'}).click()
  await page.getByRole('button',{name:'Got it'}).click()
  const jugs=page.getByRole('button',{name:/^Jug /})
  const labels=await jugs.evaluateAll(nodes=>nodes.map(n=>n.getAttribute('aria-label')))
  const fields=labels.map(s=>s.match(/^Jug (\d+), (\d+) of (\d+), target (\d+)$/).slice(1).map(Number))
  const start=fields.map(v=>v[1]), capacity=fields.map(v=>v[2]), target=fields.map(v=>v[3])
  const queue=[[start,[]]], seen=new Set([start.join(',')])
  let solved=null
  for(let index=0;index<queue.length;index++){
    const [water,path]=queue[index]
    if(water.every((n,i)=>n===target[i])){solved=path;break}
    for(let from=0;from<3;from++)for(let to=0;to<3;to++){
      if(from===to)continue
      const amount=Math.min(water[from],capacity[to]-water[to])
      if(!amount)continue
      const next=[...water];next[from]-=amount;next[to]+=amount
      const key=next.join(',')
      if(!seen.has(key)){seen.add(key);queue.push([next,[...path,[from,to]]])}
    }
  }
  expect(solved).not.toBeNull()
  for(const [from,to] of solved){await jugs.nth(from).click();await jugs.nth(to).click()}
  await expect(page.getByRole('status').filter({hasText:'Puzzle solved!'})).toBeVisible()
  await expect(page.locator('#record')).toContainText('Solved 1')
})

test('Today uses the shared daily slate, locks later tiers and parks attempts without paying twice',async({page},testInfo)=>{
  await page.clock.install({time:new Date('2026-12-25T12:00:00Z')})
  await page.goto('/')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await page.getByRole('button',{name:'Today',exact:true}).click()
  await expect(page.getByLabel('Daily day',{exact:true})).toHaveValue('2026-12-25')
  await expect(page.getByRole('option',{name:'Solar',exact:true})).toBeDisabled()
  const cards=page.locator('#dailyCards').getByRole('button')
  await expect(cards).toHaveCount(5)
  await page.screenshot({path:testInfo.outputPath('today.png'),fullPage:true})
  const firstName=await cards.first().innerText()
  await cards.first().click()
  await page.getByRole('button',{name:'Got it'}).click()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
  await expect(page.getByRole('heading',{name:firstName,exact:true})).toBeVisible()
  await page.getByRole('button',{name:'Back to puzzles'}).click()
  await expect(cards).toHaveCount(5)
  const saved=page.getByRole('region',{name:'Saved puzzles'}).getByRole('button')
  await expect(saved).toHaveCount(1)
  await page.reload()
  await expect(saved).toHaveCount(1,{timeout:30000})
  await saved.click()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
  await expect(page.getByRole('heading',{name:firstName,exact:true})).toBeVisible()
  await expect(page.getByRole('group',{name:firstName+' board'})).toBeVisible()
  await page.getByRole('button',{name:'Back to puzzles'}).click()
  await expect(page.locator('#dailyRewards')).toContainText('Stardust 0')
  await page.getByRole('button',{name:'Explore',exact:true}).click()
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled()
  await expect(saved).toHaveCount(1)
})

test.describe('Installable offline shell',()=>{
  test.use({serviceWorkers:'allow'})
  test('reloads, starts a real local puzzle and preserves progress without network',async({page,context})=>{
    await page.goto('/?seed=42')
    await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
    const manifest=await page.request.get('/manifest.webmanifest')
    expect(manifest.ok()).toBe(true)
    expect((await manifest.json()).display).toBe('standalone')
    await expect.poll(()=>page.evaluate(()=>!!navigator.serviceWorker.controller),{timeout:30000}).toBe(true)
    await context.setOffline(true)
    await page.reload()
    await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
    await page.getByRole('button',{name:'New puzzle'}).click()
    await page.getByRole('button',{name:'Got it'}).click()
    await page.getByRole('button',{name:/^Row \d+, column \d+, empty$/}).first().click()
    await page.getByRole('button',{name:'Enter 1',exact:true}).click()
    await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
    await page.reload()
    await expect(page.getByRole('button',{name:'Resume'})).toBeEnabled({timeout:30000})
    await page.getByRole('button',{name:'Resume'}).click()
    await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
    await expect(page.getByRole('button',{name:'Undo',exact:true})).toBeEnabled()
    await context.setOffline(false)
  })
})

test('one real pointer drag paints a grouped nonogram stroke and one Undo removes it',async({page})=>{
  await page.goto('/?seed=42')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await page.getByRole('combobox',{name:'Puzzle',exact:true}).selectOption('nonogram')
  await page.getByRole('button',{name:'New puzzle'}).click()
  await page.getByRole('button',{name:'Got it'}).click()
  const board=page.getByRole('group',{name:'Nonogram board'})
  const cells=board.getByRole('button')
  await expect(cells.nth(0)).toBeEnabled();await expect(cells.nth(1)).toBeEnabled()
  const a=await cells.nth(0).boundingBox(),b=await cells.nth(1).boundingBox()
  await page.mouse.move(a.x+a.width/2,a.y+a.height/2)
  await page.mouse.down()
  await page.mouse.move(b.x+b.width/2,b.y+b.height/2,{steps:8})
  await page.mouse.up()
  await expect(cells.nth(0)).toHaveClass(/filled/)
  await expect(cells.nth(1)).toHaveClass(/filled/)
  await page.getByRole('button',{name:'Undo',exact:true}).click()
  await expect(board.locator('.filled')).toHaveCount(0)
})
test('a selected peg can be deselected and another source selected before a legal move',async({page})=>{
  await page.goto('/?seed=42')
  await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
  await page.getByRole('combobox',{name:'Puzzle',exact:true}).selectOption('towerOfHanoi')
  await page.getByRole('button',{name:'New puzzle'}).click()
  await page.getByRole('button',{name:'Got it'}).click()
  const board=page.locator('#board'),source=board.locator('button:enabled').first()
  await source.click()
  await expect(board.locator('.selected')).toHaveCount(1)
  await board.locator('button.selected').click()
  await expect(board.locator('.selected')).toHaveCount(0)
  await board.locator('button:enabled').last().click()
  await expect(board.locator('.selected')).toHaveCount(1)
  await board.locator('button.destination:enabled').first().click()
  await expect(page.getByRole('button',{name:'Undo',exact:true})).toBeEnabled()
})

test('real previous-schema local save upgrades without losing paid attempt, board or undo',async({page})=>{
  const fixture=JSON.parse(readFileSync(new URL('./fixtures/web-save-v1.json',import.meta.url),'utf8'))
  await page.clock.install({time:new Date(1798171200000)})
  // An actual older WASM-produced save, not a shortcut for an in-game action.
  await page.addInitScript(save=>{if(!localStorage.getItem('logiverse.web.v1'))localStorage.setItem('logiverse.web.v1',save)},fixture.save)
  await page.goto('/')
  await expect(page.getByRole('button',{name:'Resume',exact:true})).toBeEnabled({timeout:30000})
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
  await page.getByRole('button',{name:'Resume',exact:true}).click()
  await expect(page.getByRole('button',{name:'Row 1, column 2, 1',exact:true})).toBeVisible()
  await expect(page.getByRole('button',{name:'Undo',exact:true})).toBeEnabled()
  await page.getByRole('button',{name:'Undo',exact:true}).click()
  await expect(page.getByRole('button',{name:'Row 1, column 2, empty',exact:true})).toBeVisible()
  expect(await page.evaluate(()=>JSON.parse(localStorage.getItem('logiverse.web.v1')).schema)).toBe(2)
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
})

test.describe('Versioned offline fallback',()=>{
  test.use({serviceWorkers:'allow'})
  test('an evicted runtime asset rejects newer network bytes, then restores the old save',async({page})=>{
    await page.goto('/?seed=42')
    await expect(page.getByRole('button',{name:'New puzzle'})).toBeEnabled({timeout:30000})
    await expect.poll(()=>page.evaluate(()=>!!navigator.serviceWorker.controller),{timeout:30000}).toBe(true)
    await page.getByRole('button',{name:'New puzzle'}).click()
    await page.getByRole('button',{name:'Got it'}).click()
    const cell=page.getByRole('button',{name:/^Row \d+, column \d+, empty$/}).first()
    const label=(await cell.getAttribute('aria-label')).replace('empty','1')
    await cell.click()
    await page.getByRole('button',{name:'Enter 1',exact:true}).click()
    await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
    // Technical fault injection: evict a cached executable, not any game data.
    const evicted=await page.evaluate(async()=>{
      const url=new URL('./app.js',location.href).href
      for(const name of await caches.keys()){
        if(!name.startsWith('logiverse-preview-'))continue
        const cache=await caches.open(name)
        if(await cache.match(url))return cache.delete(url)
      }
      return false
    })
    expect(evicted).toBe(true)
    const path=new URL('./dist/app.js',import.meta.url), original=readFileSync(path)
    try{
      // Simulate a newer deployment at the canonical runtime URL.
      writeFileSync(path,'export {} // Different version of app.js\n')
      await page.reload()
      await expect(page.getByRole('status').filter({hasText:'This preview version is incomplete'})).toBeVisible({timeout:15000})
    }finally{writeFileSync(path,original)}
    await page.reload()
    await expect(page.getByRole('button',{name:'Resume',exact:true})).toBeEnabled({timeout:30000})
    await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
    await page.getByRole('button',{name:'Resume',exact:true}).click()
    await expect(page.getByRole('button',{name:label,exact:true})).toBeVisible()
    await expect(page.getByRole('button',{name:'Undo',exact:true})).toBeEnabled()
  })
})
