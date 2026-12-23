import { test, expect } from '@playwright/test'

test('shared WASM engine and resources', async ({ page })=>{
  await page.goto('/')
  const result=await page.evaluate(async()=>{
    const {init}=await import('/engine/index.js')
    return JSON.parse((await init({})).exports.webEngineSmoke())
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
