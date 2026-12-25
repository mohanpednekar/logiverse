import {test} from 'node:test'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {gzipSync} from 'node:zlib'
import {mkdtemp,mkdir,readFile,writeFile,readdir,rm,unlink,symlink,truncate,lstat,cp} from 'node:fs/promises'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {fileURLToPath} from 'node:url'
import {assembleSite} from './assemble-site.mjs'

const sha=bytes=>createHash('sha256').update(bytes).digest('hex')
const site=fileURLToPath(new URL('../site/',import.meta.url))
const headers=`/web/*
  Content-Security-Policy: default-src 'none'; script-src 'self' 'wasm-unsafe-eval' 'sha256-example'; style-src 'self'; connect-src 'self'
  X-Content-Type-Options: nosniff
  Referrer-Policy: no-referrer
  Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=()
  Cache-Control: no-cache
`
async function fixture(t){
  const root=await mkdtemp(join(tmpdir(),'logiverse-assembly-'))
  t.after(()=>rm(root,{recursive:true,force:true}))
  const web=join(root,'web'),out=join(root,'assembled')
  await mkdir(join(web,'engine'),{recursive:true})
  const names=['index.html','app.js','style.css','boards.js','wasm-payload.js','manifest.webmanifest',
    'engine/index.js','icon-180.png','icon-192.png','icon-512.png','icon.png']
  const files=Object.fromEntries(names.map(name=>['./'+name,Buffer.from('assembly fixture: '+name)]))
  // Tiny valid WASM header and deterministic gzip, for transport/assembly tests only.
  // The actual 70 MB native engine is verified independently in the checked browser artifact.
  const raw=Buffer.from('0061736d01000000','hex'),packed=gzipSync(raw,{level:9})
  const payload={encoding:'gzip',sourceBytes:raw.length,sourceSha256:sha(raw),compressedBytes:packed.length,
    parts:[{file:'payload-000.bin',bytes:packed.length,sha256:sha(packed)}]}
  files['./engine/payload-000.bin']=packed
  files['./engine/wasm-payload.json']=Buffer.from(JSON.stringify(payload))
  for(const [path,bytes] of Object.entries(files))await writeFile(join(web,path.slice(2)),bytes)
  await writeFile(join(web,'engine/package.json'),'unused packaging metadata')
  await writeFile(join(web,'_headers'),headers)
  const options={site,web,out,ready:true,headersSha256:sha(headers)}
  async function writeWorker(){
    const inventory=Object.keys(files).sort(),checks=Object.fromEntries(inventory.map(path=>[path,sha(files[path])]))
    // Same literal inventory layout produced by build-offline-shell.mjs.
    const worker='// Generated fixture\nconst VERSION="0123456789abcdef0123", FILES='+JSON.stringify(inventory)+', CHECKS='+JSON.stringify(checks)+'\n'
    await writeFile(join(web,'service-worker.js'),worker)
    options.workerSha256=sha(worker)
  }
  await writeWorker()
  return {web,out,files,payload,options,writeWorker}
}
async function absent(path){await assert.rejects(lstat(path),e=>e.code==='ENOENT')}
function effectiveHeaders(source,path){
  // Check the ordering emitted for Cloudflare's documented broad/narrow detach semantics.
  const result=new Map()
  let applies=false
  for(const line of source.split('\n')){
    if(!line.trim())continue
    if(!line.startsWith(' ')){
      applies=line.endsWith('*')?path.startsWith(line.slice(0,-1)):path===line
      continue
    }
    if(!applies)continue
    const text=line.trim()
    if(text.startsWith('! ')){result.delete(text.slice(2).toLowerCase());continue}
    const index=text.indexOf(': '),name=text.slice(0,index).toLowerCase(),value=text.slice(index+2)
    result.set(name,[...(result.get(name)??[]),value])
  }
  return result
}
test('stages the exact runtime and worker, root header detaches and live copy only in fresh output',async t=>{
  const f=await fixture(t)
  const originalLanding=await readFile(join(site,'index.html'),'utf8')
  const originalHeaders=await readFile(join(site,'_headers'),'utf8')
  const result=await assembleSite(f.options)
  assert.equal(result.runtimeFiles,Object.keys(f.files).length)
  assert.equal(result.sourceSha256,f.payload.sourceSha256)
  for(const [path,bytes] of Object.entries(f.files))assert.deepEqual(await readFile(join(f.out,'web',path.slice(2))),bytes)
  assert.equal(sha(await readFile(join(f.out,'web/service-worker.js'))),f.options.workerSha256)
  await absent(join(f.out,'web/_headers'))
  await absent(join(f.out,'web/engine/package.json'))
  await absent(join(f.out,'web/engine/LogiverseWeb.wasm'))
  assert.equal(await readFile(join(site,'index.html'),'utf8'),originalLanding)
  assert.equal(await readFile(join(site,'_headers'),'utf8'),originalHeaders)
  assert.match(originalLanding,/Web &amp; PWA · Coming soon/)
  const staged=await readFile(join(f.out,'index.html'),'utf8')
  assert.match(staged,/href="\/web\/">Play web beta/)
  assert.match(staged,/TestFlight · Opening soon/)
  assert.match(staged,/League practice is local, not ranked/)
  assert.match(staged,/Add to Home Screen or Install app/)
  assert.doesNotMatch(staged,/Web &amp; PWA · Coming soon|Browser\/PWA in development/)
  for(const path of ['privacy/index.html','support/index.html','ios/index.html','watch/index.html','404.html','style.css','robots.txt','sitemap.xml'])
    assert.deepEqual(await readFile(join(f.out,path)),await readFile(join(site,path)))
  const privacy=await readFile(join(f.out,'privacy/index.html'),'utf8')
  assert.match(privacy,/local storage/)
  assert.match(privacy,/Cloudflare’s privacy policy/)
  assert.match(privacy,/native iPhone, iPad or Apple Watch/)
  const merged=await readFile(join(f.out,'_headers'),'utf8')
  assert.ok(merged.startsWith(originalHeaders.trimEnd()+'\n\n/web/*\n'))
  assert.match(merged,/\/web\/\*\n  ! Content-Security-Policy\n  ! Cache-Control\n  ! Referrer-Policy\n  Content-Security-Policy:/)
  for(const path of ['/web/','/web/app.js']){
    const actual=effectiveHeaders(merged,path)
    assert.deepEqual(actual.get('content-security-policy'),[headers.split('\n').find(l=>l.includes('Content-Security-Policy:')).split(': ').slice(1).join(': ')])
    assert.deepEqual(actual.get('cache-control'),['no-cache'])
    assert.deepEqual(actual.get('referrer-policy'),['no-referrer'])
    assert.deepEqual(actual.get('x-content-type-options'),['nosniff'])
  }
  assert.deepEqual(effectiveHeaders(merged,'/'),effectiveHeaders(originalHeaders,'/'))
})
test('requires explicit readiness and trusted worker/header digests without creating a partial output',async t=>{
  const f=await fixture(t)
  await assert.rejects(assembleSite({...f.options,ready:false}),/--ready/)
  await assert.rejects(assembleSite({...f.options,workerSha256:'untrusted'}),/trusted/i)
  await assert.rejects(assembleSite({...f.options,workerSha256:'f'.repeat(64)}),/stale/i)
  await writeFile(join(f.web,'_headers'),headers+'\n')
  await assert.rejects(assembleSite(f.options),/stale/i)
  await absent(f.out)
})
test('missing or same-size corrupted runtime assets fail before staging',async t=>{
  const f=await fixture(t),path=join(f.web,'app.js')
  const original=await readFile(path)
  const changed=Buffer.from(original);changed[0]^=1
  await writeFile(path,changed)
  await assert.rejects(assembleSite(f.options),/changed runtime asset: app.js/)
  await unlink(path)
  await assert.rejects(assembleSite(f.options),/Missing checked runtime asset: app.js/)
  await absent(f.out)
})
test('valid worker hashes cannot hide a disallowed path or falsified native WASM digest',async t=>{
  const f=await fixture(t)
  f.files['./../escape']=Buffer.from('unsafe')
  await f.writeWorker()
  await assert.rejects(assembleSite(f.options),/Unsafe or incomplete worker inventory/)
  delete f.files['./../escape']
  f.payload.sourceSha256='0'.repeat(64)
  f.files['./engine/wasm-payload.json']=Buffer.from(JSON.stringify(f.payload))
  await writeFile(join(f.web,'engine/wasm-payload.json'),f.files['./engine/wasm-payload.json'])
  await f.writeWorker()
  await assert.rejects(assembleSite(f.options),/does not reproduce exact native WASM/)
  await absent(f.out)
})
test('raw WASM, symlinks and oversized artifacts are rejected even outside runtime inventory',async t=>{
  const f=await fixture(t),raw=join(f.web,'engine/LogiverseWeb.wasm')
  await writeFile(raw,'raw')
  await assert.rejects(assembleSite(f.options),/Raw WASM/)
  await unlink(raw)
  const link=join(f.web,'unsafe-link')
  await symlink(join(f.web,'app.js'),link)
  await assert.rejects(assembleSite(f.options),/Symlink or non-file/)
  await unlink(link)
  const oversized=join(f.web,'oversized.bin')
  await writeFile(oversized,'')
  await truncate(oversized,25*1024*1024)
  await assert.rejects(assembleSite(f.options),/25 MiB/)
  await absent(f.out)
})
test('never overwrites existing output or stages inside a source directory',async t=>{
  const f=await fixture(t)
  await mkdir(f.out)
  await writeFile(join(f.out,'keep.txt'),'keep')
  await assert.rejects(assembleSite(f.options),/Output already exists/)
  assert.deepEqual(await readdir(f.out),['keep.txt'])
  assert.equal(await readFile(join(f.out,'keep.txt'),'utf8'),'keep')
  await assert.rejects(assembleSite({...f.options,out:join(f.web,'deployment')}),/outside both/)
  await absent(join(f.web,'deployment'))
})

test('rejects unexpected landing collisions and stale beta markers; preserves all source pages',async t=>{
  const f=await fixture(t),clone=join(join(f.out,'..'),'landing-copy')
  await cp(site,clone,{recursive:true})
  const collision=join(clone,'web/boards.js')
  await writeFile(collision,'an unrelated existing landing asset')
  await assert.rejects(assembleSite({...f.options,site:clone}),/Would overwrite an existing landing page/)
  assert.equal(await readFile(collision,'utf8'),'an unrelated existing landing asset')
  await unlink(collision)
  const index=join(clone,'index.html'),html=await readFile(index,'utf8')
  await writeFile(index,html.replace('Browser/PWA in development','A different status'))
  await assert.rejects(assembleSite({...f.options,site:clone}),/Landing web status markers changed/)
  await absent(f.out)
})

test('output ancestor aliases cannot redirect staging into the checked artifact',async t=>{
  const f=await fixture(t),alias=join(f.out,'..','web-alias')
  await symlink(f.web,alias)
  // Parent alias/engine is a real directory after following the ancestor, but belongs
  // to the input. Lexical checks alone would incorrectly allow the staged output.
  await assert.rejects(assembleSite({...f.options,out:join(alias,'engine','deployment')}),/outside both/)
  await absent(join(f.web,'engine','deployment'))
})
