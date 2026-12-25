// Generate a content-addressed, relative-scope offline shell after the real
// WASM package and static UI are staged. Never cache third-party ads or requests.
import {readdir,readFile,writeFile} from 'node:fs/promises'
import {resolve,relative} from 'node:path'
import {createHash} from 'node:crypto'
const root=resolve('dist')
async function walk(dir) {
  const out=[]
  for(const e of await readdir(dir,{withFileTypes:true})){
    const path=resolve(dir,e.name)
    if(e.isDirectory())out.push(...await walk(path))
    else if(e.isFile()&&!['service-worker.js','.DS_Store'].includes(e.name))out.push(path)
  }
  return out
}
const paths=(await walk(root)).sort()
const hash=createHash('sha256')
for(const p of paths){hash.update(relative(root,p));hash.update(await readFile(p))}
const version=hash.digest('hex').slice(0,20)
const files=paths.map(p=>'./'+relative(root,p).replaceAll('\\','/'))
await writeFile(resolve(root,'service-worker.js'), `// Generated from the exact staged static WebAssembly preview. Do not edit.
const VERSION=${JSON.stringify(version)}, FILES=${JSON.stringify(files)}
const scope=self.registration.scope
const prefix='logiverse-preview-'+scope+'-'
const key=prefix+VERSION
const urls=new Set(FILES.map(path=>new URL(path,scope).href))
self.addEventListener('install', e=>e.waitUntil((async()=>{
  const cache=await caches.open(key)
  try{
    // A new offline shell must be complete before activation. Reload requests
    // bypass the HTTP cache so this release cannot mix old JS and new WASM.
    await cache.addAll(FILES.map(path=>new Request(new URL(path,scope),{cache:'reload'})))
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
