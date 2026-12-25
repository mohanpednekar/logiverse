import {test,expect} from '@playwright/test'
import {createHash} from 'node:crypto'
import {gunzipSync} from 'node:zlib'

test('exact nested /web/ runtime respects production CSP, installs and preserves a real solve edit offline',async({page,context})=>{
  const foreign=[],errors=[]
  page.on('request',request=>{const url=new URL(request.url());if(!['http://127.0.0.1:4173','null'].includes(url.origin))foreign.push(url.origin)})
  page.on('pageerror',error=>errors.push(error.message))
  page.on('console',message=>{if(message.type()==='error'&&/content.security.policy|refused to (load|execute|connect)|violates.*directive/i.test(message.text()))errors.push({message:message.text(),location:message.location()})})
  const response=await page.goto('/web/?seed=42')
  expect(response.status()).toBe(200)
  const csp=response.headers()['content-security-policy']
  expect(csp).toContain("default-src 'none'")
  expect(csp).toContain("script-src 'self' 'wasm-unsafe-eval'")
  expect(csp).toContain("connect-src 'self'")
  expect(csp).not.toContain("'unsafe-eval'")
  expect(csp).not.toContain('google')
  await expect(page.getByRole('button',{name:'New puzzle',exact:true})).toBeEnabled({timeout:60000})
  const manifestResponse=await page.request.get('/web/manifest.webmanifest')
  expect(manifestResponse.ok()).toBe(true)
  const manifest=await manifestResponse.json()
  expect(manifest.display).toBe('standalone')
  for(const size of [192,512,1024]){
    const icon=manifest.icons.find(i=>i.sizes===size+'x'+size)
    expect(icon).toBeTruthy()
    const png=await page.request.get(new URL(icon.src,manifestResponse.url()).href)
    expect(png.ok()).toBe(true)
    const bytes=await png.body()
    expect(bytes.readUInt32BE(16)).toBe(size);expect(bytes.readUInt32BE(20)).toBe(size)
  }
  const touch=await page.request.get('/web/icon-180.png')
  expect(touch.ok()).toBe(true)
  const touchBytes=await touch.body()
  expect(touchBytes.readUInt32BE(16)).toBe(180);expect(touchBytes.readUInt32BE(20)).toBe(180)
  expect(new URL(manifest.start_url,manifestResponse.url()).pathname).toBe('/web/')
  const scope=await page.evaluate(async()=>{const registration=await navigator.serviceWorker.getRegistration();return registration?.scope??null})
  if(scope)expect(new URL(scope).pathname).toBe('/web/')
  await expect.poll(()=>page.evaluate(()=>navigator.serviceWorker.controller?.scriptURL??''),{timeout:60000}).toContain('/web/service-worker.js')
  const payloadResponse=await page.request.get('/web/engine/wasm-payload.json')
  expect(payloadResponse.ok()).toBe(true)
  const payload=await payloadResponse.json(),parts=[]
  expect(payload.encoding).toBe('gzip')
  for(const part of payload.parts){
    const response=await page.request.get(new URL(part.file,payloadResponse.url()).href)
    expect(response.ok()).toBe(true)
    const bytes=await response.body()
    expect(bytes.length).toBe(part.bytes)
    expect(bytes.length).toBeLessThan(25*1024*1024)
    expect(createHash('sha256').update(bytes).digest('hex')).toBe(part.sha256)
    parts.push(bytes)
  }
  const compressed=Buffer.concat(parts)
  expect(compressed.length).toBe(payload.compressedBytes)
  const raw=gunzipSync(compressed)
  expect(raw.length).toBe(payload.sourceBytes)
  expect(createHash('sha256').update(raw).digest('hex')).toBe(payload.sourceSha256)
  expect(raw.subarray(0,4).toString('hex')).toBe('0061736d')
  const rawResponse=await page.request.get('/web/engine/LogiverseWeb.wasm')
  expect(rawResponse.status()).toBe(404)
  const worker=await page.request.get('/web/service-worker.js')
  expect(worker.ok()).toBe(true)
  const workerSource=await worker.text()
  for(const path of ['./engine/index.js','./engine/wasm-payload.json','./wasm-payload.js','./engine/vendor/browser_wasi_shim/dist/index.js','./icon-192.png','./icon-512.png',...payload.parts.map(p=>'./engine/'+p.file)])expect(workerSource).toContain(path)
  expect(workerSource).not.toContain('/test/adapters/')
  expect(workerSource).not.toContain('package.json')
  expect(workerSource).not.toContain('LogiverseWeb.wasm')
  await page.getByRole('button',{name:'New puzzle',exact:true}).click()
  await page.getByRole('button',{name:'Got it',exact:true}).click()
  const board=page.getByRole('group',{name:'Sudoku board',exact:true})
  const first=board.getByRole('button',{name:/^Row \d+, column \d+, empty$/}).first()
  const label=await first.getAttribute('aria-label')
  await first.click()
  await page.getByRole('button',{name:'Enter 1',exact:true}).click()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
  // Do not screenshot under strict CSP: WebKit's screenshot instrumentation injects a
  // stylesheet even with caret:'initial'. Keep the actual game free of all violations.
  expect(errors).toEqual([])
  await context.setOffline(true)
  await page.reload()
  await expect(page.getByRole('button',{name:'Resume',exact:true})).toBeEnabled({timeout:60000})
  await page.getByRole('button',{name:'Resume',exact:true}).click()
  await expect(board.getByRole('button',{name:label.replace('empty','1'),exact:true})).toBeVisible()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
  await expect(page.getByRole('button',{name:/^Undo/})).toBeEnabled()
  await page.getByRole('button',{name:/^Undo/}).click()
  await expect(board.getByRole('button',{name:label,exact:true})).toBeVisible()
  await expect(page.getByLabel('Photon Core')).toHaveText('Core 9/10')
  expect(foreign).toEqual([])
  expect(errors).toEqual([])
})

test('production CSP rejects an unlisted inline script instead of running it',async({page})=>{
  const response=await page.goto('/web/csp-probe')
  expect(response.status()).toBe(200)
  expect(response.headers()['content-security-policy']).toContain("script-src 'self'")
  await expect(page.locator('#probe')).toHaveText('Not executed')
  await expect(page.getByText('Unexpected execution',{exact:true})).toHaveCount(0)
})

test('corrupted same-size compressed engine bytes fail closed through the actual app',async({page})=>{
  let intercepted=false
  await page.route('**/engine/payload-000.bin',async route=>{
    // Technical integrity fault only, not game state manipulation.
    const original=await route.fetch()
    const bytes=await original.body()
    expect(bytes.length).toBeGreaterThan(0)
    bytes[0]^=1;intercepted=true
    await route.fulfill({response:original,body:bytes})
  })
  await page.goto('/web/')
  await expect(page.locator('#status')).toContainText('Web preview unavailable',{timeout:60000})
  await expect(page.getByRole('button',{name:'New puzzle',exact:true})).toBeDisabled()
  expect(intercepted).toBe(true)
})
