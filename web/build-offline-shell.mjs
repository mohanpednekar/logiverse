// Generate a content-addressed, relative-scope offline shell after the real
// WASM package and static UI are staged. Never cache third-party ads or requests.
import {readdir,readFile,writeFile} from 'node:fs/promises'
import {resolve,relative,sep} from 'node:path'
import {createHash} from 'node:crypto'
const root=resolve('dist')
const shellFiles=new Set(['index.html','app.js','boards.js','style.css','rewarded.js','h5-test.js','icon.png','manifest.webmanifest'])
async function walk(dir) {
  const out=[]
  for(const e of await readdir(dir,{withFileTypes:true})){
    if(e.name.startsWith('.'))continue
    const path=resolve(dir,e.name)
    const rel=relative(root,path).split(sep).join('/')
    if(e.isDirectory() && rel.startsWith('engine'))out.push(...await walk(path))
    else if(e.isFile()&&(shellFiles.has(rel)||(rel.startsWith('engine/')&&/\.(?:js|mjs|wasm)$/.test(rel))))out.push(path)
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
for(const file of [...shellFiles,'engine/index.js','engine/LogiverseWeb.wasm'])if(!files.includes('./'+file))throw Error('Missing offline runtime file '+file)
await writeFile(resolve(root,'service-worker.js'), `// Generated from the exact staged static WebAssembly preview. Do not edit.
const VERSION=${JSON.stringify(version)}, FILES=${JSON.stringify(files)}, CHECKS=${JSON.stringify(checks)}
const scope=self.registration.scope
const prefix='logiverse-preview-'+scope+'-'
const key=prefix+VERSION
const urls=new Set(FILES.map(path=>new URL(path,scope).href))
self.addEventListener('install', e=>e.waitUntil((async()=>{
  const cache=await caches.open(key)
  try{
    // A new offline shell must be complete before activation. Reload requests
    // bypass the HTTP cache so this release cannot mix old JS and new WASM.
    for(const path of FILES){
      const request=new Request(new URL(path,scope),{cache:'reload'})
      const response=await fetch(request)
      if(!response.ok)throw Error('Offline asset unavailable')
      const digest=new Uint8Array(await crypto.subtle.digest('SHA-256',await response.clone().arrayBuffer()))
      const actual=Array.from(digest,v=>v.toString(16).padStart(2,'0')).join('')
      if(actual!==CHECKS[path])throw Error('Offline asset version mismatch')
      await cache.put(request,response)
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
      e.respondWith(caches.open(key).then(cache=>cache.match(new URL('index.html',scope).href)).then(response=>response||fetch(e.request)))
    }
    return
  }
  if(urls.has(url.href))e.respondWith(caches.open(key).then(cache=>cache.match(e.request)).then(response=>response||fetch(e.request)))
})
`)
