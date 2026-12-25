// Generate a content-addressed, relative-scope offline shell after the real
// WASM package and static UI are staged. Never cache third-party ads or requests.
import {readdir,readFile,writeFile,stat} from 'node:fs/promises'
import {resolve,relative,sep} from 'node:path'
import {createHash} from 'node:crypto'
const root=resolve('dist')
const shellFiles=new Set(['index.html','app.js','wasm-payload.js','boards.js','style.css','rewarded.js','h5-test.js','icon.png','icon-180.png','icon-192.png','icon-512.png','manifest.webmanifest'])
const runtimeDirectories=new Set(['engine','engine/platforms','engine/vendor','engine/vendor/browser_wasi_shim','engine/vendor/browser_wasi_shim/dist'])
const runtimeDirectory=rel=>runtimeDirectories.has(rel)||rel.startsWith('engine/vendor/browser_wasi_shim/dist/')
const runtimeFile=rel=>rel==='engine/wasm-payload.json'||/^engine\/payload-\d{3}\.bin$/.test(rel)||/^engine\/[^/]+\.(?:js|mjs|wasm)$/.test(rel)||
  /^engine\/platforms\/[^/]+\.(?:js|mjs)$/.test(rel)||
  (rel.startsWith('engine/vendor/browser_wasi_shim/dist/')&&/\.(?:js|mjs|wasm)$/.test(rel))
async function walk(dir) {
  const out=[]
  for(const e of await readdir(dir,{withFileTypes:true})){
    if(e.name.startsWith('.'))continue
    const path=resolve(dir,e.name)
    const rel=relative(root,path).split(sep).join('/')
    if(e.isDirectory() && runtimeDirectory(rel))out.push(...await walk(path))
    else if(e.isFile()&&(shellFiles.has(rel)||runtimeFile(rel)))out.push(path)
  }
  return out
}
const paths=(await walk(root)).sort()
const hash=createHash('sha256')
hash.update(await readFile(new URL(import.meta.url)))
const checks={}
for(const p of paths){
  const relativePath='./'+relative(root,p).split(sep).join('/')
  const bytes=await readFile(p)
  checks[relativePath]=createHash('sha256').update(bytes).digest('hex')
  hash.update(relativePath);hash.update(bytes)
}
const version=hash.digest('hex').slice(0,20)
const files=paths.map(p=>'./'+relative(root,p).split(sep).join('/'))
const payload=JSON.parse(await readFile(resolve(root,'engine/wasm-payload.json'),'utf8'))
for(const file of [...shellFiles,'engine/index.js','engine/wasm-payload.json',...payload.parts.map(p=>'engine/'+p.file)])if(!files.includes('./'+file))throw Error('Missing offline runtime file '+file)
if(files.includes('./engine/LogiverseWeb.wasm'))throw Error('Raw WASM must not be deployed')
await writeFile(resolve(root,'service-worker.js'), `// Generated from the exact staged static WebAssembly preview. Do not edit.
const VERSION=${JSON.stringify(version)}, FILES=${JSON.stringify(files)}, CHECKS=${JSON.stringify(checks)}
const scope=self.registration.scope
const prefix='logiverse-preview-'+scope+'-'
const key=prefix+VERSION
const pathsByURL=new Map(FILES.map(path=>[new URL(path,scope).pathname,path]))
async function verifiedResponse(path){
  const request=new Request(new URL(path,scope),{cache:'reload'})
  const response=await fetch(request)
  if(!response.ok)throw Error('Offline asset unavailable')
  const digest=new Uint8Array(await crypto.subtle.digest('SHA-256',await response.clone().arrayBuffer()))
  const actual=Array.from(digest,v=>v.toString(16).padStart(2,'0')).join('')
  if(actual!==CHECKS[path])throw Error('Offline asset version mismatch')
  return response
}
function unavailable(){return new Response('This preview version is unavailable. Reconnect and reopen after the update. Your local save is unchanged.',{status:503,headers:{'Content-Type':'text/plain; charset=utf-8','Cache-Control':'no-store'}})}
async function verifiedAsset(path){
  try{
    const cache=await caches.open(key),url=new URL(path,scope).href
    const cached=await cache.match(url)
    if(cached)return cached
    // A browser may evict one file while this worker still controls a page.
    // Only the exact installed version can refill that entry; a newer deployment
    // is never mixed with the current engine/UI.
    const response=await verifiedResponse(path)
    try{await cache.put(url,response.clone())}catch{/* Verified bytes remain safe if storage is full. */}
    return response
  }catch{return unavailable()}
}
self.addEventListener('install', e=>e.waitUntil((async()=>{
  const cache=await caches.open(key)
  try{
    // A new offline shell must be complete before activation. Reload requests
    // bypass the HTTP cache so this release cannot mix old JS and new WASM.
    for(const path of FILES){
      await cache.put(new URL(path,scope).href,await verifiedResponse(path))
    }
  }catch(error){await caches.delete(key);throw error}
})()))
self.addEventListener('activate', e=>e.waitUntil((async()=>{
  for(const cache of await caches.keys())if(cache.startsWith(prefix)&&cache!==key)await caches.delete(cache)
  await self.clients.claim()
})()))
self.addEventListener('fetch', e=>{
  if(e.request.method!=='GET')return
  const url=new URL(e.request.url)
  if(url.origin!==new URL(scope).origin)return
  if(e.request.mode==='navigate'){
    // While this worker is active, navigation and assets use one coherent,
    // complete version. Updates activate after old clients close.
    if(url.pathname===new URL(scope).pathname||url.pathname===new URL('index.html',scope).pathname){
      e.respondWith(verifiedAsset('./index.html'))
    }
    return
  }
  const path=pathsByURL.get(url.pathname)
  if(path)e.respondWith(verifiedAsset(path))
})
`)

// Cloudflare Pages applies this file at the site's deployment root. Keep the policy scoped to
// /web/ so it does not change the separate landing/portfolio. Hash the exact inline bootstrap
// and import map; never widen script/connect for the inactive H5 test provider.
const html=await readFile(resolve(root,'index.html'),'utf8')
// The checked-in document has exactly two known inline scripts. Read their literal
// markers rather than applying an HTML tag-filter regex (this is not sanitization).
const markers=['<script type="importmap">','<script type="module">']
if(html.toLowerCase().split('<script').length!==3)throw Error('Unexpected inline runtime script inventory')
const inline=markers.map(marker=>{
  const parts=html.split(marker)
  if(parts.length!==2)throw Error('Missing expected inline runtime script')
  const end=parts[1].indexOf('</script>')
  if(end<0)throw Error('Unclosed inline runtime script')
  return parts[1].slice(0,end)
})
const hashes=inline.map(body=>"'sha256-"+createHash('sha256').update(body).digest('base64')+"'")
const csp=[
  "default-src 'none'",
  "script-src 'self' 'wasm-unsafe-eval' "+hashes.join(' '),
  "style-src 'self'",
  "connect-src 'self'",
  "img-src 'self' data:",
  "font-src 'self'",
  "worker-src 'self'",
  "manifest-src 'self'",
  "frame-ancestors 'none'",
  "base-uri 'none'",
  "object-src 'none'",
  "form-action 'none'"
].join('; ')
await writeFile(resolve(root,'_headers'),[
  '/web/*',
  '  Content-Security-Policy: '+csp,
  '  X-Content-Type-Options: nosniff',
  '  Referrer-Policy: no-referrer',
  '  Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=()',
  '  Cache-Control: no-cache',
  ''
].join('\n'))

// Cloudflare Pages/Workers static individual asset cap: fail closed before upload, even for
// unexpected generated files. No runtime backend or bucket is required.
async function checkAssetSizes(dir){
  for(const entry of await readdir(dir,{withFileTypes:true})){
    const path=resolve(dir,entry.name)
    if(entry.isDirectory()){await checkAssetSizes(path);continue}
    if(!entry.isFile())throw Error('Unexpected deployable non-file '+relative(root,path))
    const size=(await stat(path)).size
    if(size>=25*1024*1024)throw Error('Static asset exceeds 25 MiB host limit: '+relative(root,path)+' ('+size+' bytes)')
  }
}
await checkAssetSizes(root)
