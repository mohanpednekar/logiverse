// Assemble a checked browser artifact and the existing standalone landing into one static site.
// Only explicit --ready inputs create live web-beta copy in the staged output. Never deploy here.
import {createHash} from 'node:crypto'
import {readFile,writeFile,readdir,lstat,realpath,mkdir,mkdtemp,copyFile,rename,rm} from 'node:fs/promises'
import {resolve,relative,dirname,basename,join,sep} from 'node:path'
import {fileURLToPath} from 'node:url'
import {gunzipSync} from 'node:zlib'

const LIMIT=25*1024*1024
const sha=bytes=>createHash('sha256').update(bytes).digest('hex')
const validHash=value=>typeof value==='string'&&/^[a-f0-9]{64}$/.test(value)
const slash=path=>path.split(sep).join('/')
const fail=message=>{throw Error(message)}
const within=(parent,child)=>{const rel=relative(parent,child);return rel===''||(!rel.startsWith('..'+sep)&&rel!=='..'&&!rel.startsWith(sep))}
async function exists(path){try{await lstat(path);return true}catch(e){if(e.code==='ENOENT')return false;throw e}}
async function regularFiles(root){
  if(!(await lstat(root)).isDirectory())fail('Expected regular directory: '+root)
  const files=[]
  async function visit(dir){
    for(const entry of await readdir(dir,{withFileTypes:true})){
      const path=join(dir,entry.name),rel=slash(relative(root,path))
      if(entry.isDirectory()){await visit(path);continue}
      if(!entry.isFile())fail('Symlink or non-file is not deployable: '+rel)
      if((await lstat(path)).size>=LIMIT)fail('Static asset reaches 25 MiB limit: '+rel)
      if(rel.toLowerCase().endsWith('.wasm'))fail('Raw WASM is not deployable: '+rel)
      files.push(rel)
    }
  }
  await visit(root)
  return files.sort()
}
function safeRuntimePath(path){
  if(typeof path!=='string'||!path.startsWith('./'))return false
  const parts=path.slice(2).split('/')
  return parts.length>0&&parts.every(p=>p!=='.'&&p!=='..'&&/^[A-Za-z0-9_.-]+$/.test(p))&&
    !parts.some(p=>p.startsWith('.')||p==='_headers'||p==='service-worker.js')&&!path.toLowerCase().endsWith('.wasm')&&
    path!=='./_headers'&&path!=='./service-worker.js'
}
function workerInventory(worker){
  // Parse the exact generated JSON fields, never execute the supplied service worker.
  const line=worker.split('\n').find(l=>l.startsWith('const VERSION='))
  if(!line)fail('Missing generated worker inventory')
  const filesAt=line.indexOf(', FILES='),checksAt=line.indexOf(', CHECKS=')
  if(filesAt<0||checksAt<=filesAt)fail('Invalid generated worker inventory')
  let version,files,checks
  try{
    version=JSON.parse(line.slice('const VERSION='.length,filesAt))
    files=JSON.parse(line.slice(filesAt+', FILES='.length,checksAt))
    checks=JSON.parse(line.slice(checksAt+', CHECKS='.length,line.endsWith(';')?-1:undefined))
  }catch{fail('Invalid generated worker JSON')}
  if(typeof version!=='string'||!/^[a-f0-9]{20}$/.test(version)||!Array.isArray(files)||!files.length||
    new Set(files).size!==files.length||!files.every(safeRuntimePath)||!checks||typeof checks!=='object'||
    Object.keys(checks).length!==files.length||!files.every(path=>Object.hasOwn(checks,path)&&validHash(checks[path])))fail('Unsafe or incomplete worker inventory')
  for(const path of ['./index.html','./app.js','./boards.js','./style.css','./wasm-payload.js','./manifest.webmanifest',
    './engine/index.js','./engine/wasm-payload.json','./icon-180.png','./icon-192.png','./icon-512.png','./icon.png'])
    if(!files.includes(path))fail('Missing required runtime asset: '+path)
  return {version,files,checks}
}
function mergeHeaders(landing,artifact){
  const source=landing.trimEnd(),lines=artifact.trimEnd().split('\n')
  if(lines[0]!=='/web/*'||!lines.slice(1).every(l=>l.startsWith('  ')&&l.includes(': ')))fail('Unexpected artifact headers scope')
  const headers=new Map()
  for(const line of lines.slice(1)){
    const index=line.indexOf(': '),name=line.slice(2,index).toLowerCase()
    if(headers.has(name))fail('Duplicate artifact header: '+name)
    headers.set(name,line)
  }
  const required=['content-security-policy','x-content-type-options','referrer-policy','permissions-policy','cache-control']
  if(headers.size!==required.length||!required.every(k=>headers.has(k))||headers.get('x-content-type-options')!=='  X-Content-Type-Options: nosniff'||
    headers.get('cache-control')!=='  Cache-Control: no-cache')fail('Unexpected artifact header inventory')
  const landingLines=source.split('\n').map(l=>l.trim())
  const nosniff=landingLines.filter(l=>l.toLowerCase().startsWith('x-content-type-options:'))
  if(!landingLines.includes('/*')||landingLines.includes('/web/*')||nosniff.length!==1||nosniff[0].toLowerCase()!=='x-content-type-options: nosniff'||
    source.toLowerCase().includes('permissions-policy:'))fail('Unexpected landing headers: review wider policy before assembly')
  // Cloudflare applies matching rules in order. Detach overlapping broad values before
  // setting the artifact's narrower exact policy; inherit the one global nosniff value.
  return source+'\n\n/web/*\n'+[
    '  ! Content-Security-Policy','  ! Cache-Control','  ! Referrer-Policy',
    ...lines.slice(1).filter(l=>l!==headers.get('x-content-type-options'))
  ].join('\n')+'\n'
}
function replaceMarked(source,name,expected,replacement){
  const marker='<!-- '+name+':start -->',close='<!-- '+name+':end -->'
  const parts=source.split(marker),tail=parts.length===2?parts[1].split(close):[]
  // Fail closed if source status copy changed; do not touch independent native statuses.
  if(parts.length!==2||tail.length!==2||tail[0]!==expected)fail('Landing web status markers changed: '+name)
  return parts[0]+marker+replacement+close+tail[1]
}
function readyLanding(html){
  html=replaceMarked(html,'web-beta-cta',
    '<a class="button" href="/web/">Web &amp; PWA · Coming soon</a>',
    '<a class="button primary" href="/web/">Play web beta</a>')
  html=replaceMarked(html,'web-beta-note','Browser/PWA in development','Web beta · No account required')
  html=replaceMarked(html,'web-beta-card',
    '<article class="card"><h3>Web &amp; PWA</h3><p>The full browser game and installable web app are in development.</p><a class="textlink" href="/web/">Web/PWA status →</a></article>',
    '<article class="card"><h3>Web &amp; PWA</h3><p>Play 23 puzzle families, Today, Worlds and the evolving journey. League practice is local, not ranked. No account, live ads or purchases.</p><a class="textlink" href="/web/">Play web beta →</a><p class="note">To install, use your browser’s Add to Home Screen or Install app option. Open online first for offline play. Progress stays in this browser.</p></article>')
  return html
}
async function checkPayload(web,inventory){
  const payload=JSON.parse(await readFile(join(web,'engine/wasm-payload.json'),'utf8'))
  if(payload?.encoding!=='gzip'||!validHash(payload.sourceSha256)||!Number.isSafeInteger(payload.sourceBytes)||
    payload.sourceBytes<1||payload.sourceBytes>256*1024*1024||!Number.isSafeInteger(payload.compressedBytes)||
    payload.compressedBytes<1||payload.compressedBytes>256*1024*1024||!Array.isArray(payload.parts)||
    payload.parts.length<1||payload.parts.length>32)fail('Invalid compressed engine inventory')
  const parts=[]
  for(const [index,part] of payload.parts.entries()){
    const name='payload-'+String(index).padStart(3,'0')+'.bin'
    if(part?.file!==name||!validHash(part.sha256)||!Number.isSafeInteger(part.bytes)||part.bytes<1||part.bytes>=LIMIT||
      !inventory.files.includes('./engine/'+name)||inventory.checks['./engine/'+name]!==part.sha256)fail('Invalid compressed engine part: '+name)
    const bytes=await readFile(join(web,'engine',name))
    if(bytes.length!==part.bytes||sha(bytes)!==part.sha256)fail('Compressed engine part does not match: '+name)
    parts.push(bytes)
  }
  const compressed=Buffer.concat(parts)
  if(compressed.length!==payload.compressedBytes)fail('Compressed engine size mismatch')
  const raw=gunzipSync(compressed,{maxOutputLength:payload.sourceBytes})
  if(raw.length!==payload.sourceBytes||sha(raw)!==payload.sourceSha256||raw.subarray(0,4).toString('hex')!=='0061736d')
    fail('Compressed engine does not reproduce exact native WASM')
  return {sourceBytes:raw.length,sourceSha256:payload.sourceSha256,compressedBytes:compressed.length}
}
export async function assembleSite({site,web,out,workerSha256,headersSha256,ready=false}){
  if(!ready)fail('Explicit --ready is required for staging public-beta copy')
  if(!validHash(workerSha256)||!validHash(headersSha256))fail('Trusted checked artifact worker and headers SHA-256 are required')
  site=resolve(site);web=resolve(web);out=resolve(out)
  if(within(site,out)||within(web,out)||within(out,site)||within(out,web)||within(site,web)||within(web,site))
    fail('Use separate source directories and a fresh output outside both')
  // Check actual filesystem paths too, before writing anything. An ancestor alias must
  // never redirect an apparently separate staging directory into either input.
  const siteReal=await realpath(site),webReal=await realpath(web)
  if(!await exists(dirname(out))||!(await lstat(dirname(out))).isDirectory())fail('Output parent must be an existing regular directory')
  const realOut=join(await realpath(dirname(out)),basename(out))
  if(within(siteReal,realOut)||within(webReal,realOut)||within(realOut,siteReal)||within(realOut,webReal)||
    within(siteReal,webReal)||within(webReal,siteReal))fail('Use separate source directories and a fresh output outside both')
  out=realOut
  if(await exists(out))fail('Output already exists; choose a fresh directory')
  const siteFiles=await regularFiles(site),webFiles=await regularFiles(web)
  for(const rel of ['index.html','_headers','web/index.html','privacy/index.html','support/index.html','ios/index.html','watch/index.html','style.css','404.html'])
    if(!siteFiles.includes(rel))fail('Missing landing page: '+rel)
  if(!webFiles.includes('service-worker.js')||!webFiles.includes('_headers'))fail('Missing checked artifact worker or headers')
  const worker=await readFile(join(web,'service-worker.js'))
  const artifactHeaders=await readFile(join(web,'_headers'))
  if(sha(worker)!==workerSha256||sha(artifactHeaders)!==headersSha256)fail('Stale or changed checked artifact worker/headers')
  const inventory=workerInventory(worker.toString('utf8'))
  for(const path of inventory.files){
    const rel=path.slice(2)
    if(!webFiles.includes(rel))fail('Missing checked runtime asset: '+rel)
    const bytes=await readFile(join(web,rel))
    if(sha(bytes)!==inventory.checks[path])fail('Stale or changed runtime asset: '+rel)
    if(rel!=='index.html'&&siteFiles.includes('web/'+rel))fail('Would overwrite an existing landing page: web/'+rel)
  }
  if(siteFiles.includes('web/service-worker.js')||siteFiles.includes('web/_headers'))fail('Existing nested landing worker or headers require review')
  const payload=await checkPayload(web,inventory)
  const stagedHeaders=mergeHeaders(await readFile(join(site,'_headers'),'utf8'),artifactHeaders.toString('utf8'))
  const stagedLanding=readyLanding(await readFile(join(site,'index.html'),'utf8'))
  const staging=await mkdtemp(join(dirname(out),'.logiverse-stage-'))
  try{
    for(const rel of siteFiles){
      await mkdir(dirname(join(staging,rel)),{recursive:true})
      await copyFile(join(site,rel),join(staging,rel))
    }
    // Preserve every verified runtime byte and worker unchanged. The generated nested
    // _headers is not copied; its exact scoped values belong at the root. Ignore metadata
    // that was not in the checked worker runtime inventory (types, npm package records).
    for(const path of inventory.files){
      const rel=path.slice(2),target=join(staging,'web',rel)
      await mkdir(dirname(target),{recursive:true})
      await copyFile(join(web,rel),target)
      if(sha(await readFile(target))!==inventory.checks[path])fail('Staged runtime changed: '+rel)
    }
    await copyFile(join(web,'service-worker.js'),join(staging,'web','service-worker.js'))
    if(sha(await readFile(join(staging,'web','service-worker.js')))!==workerSha256)fail('Staged worker changed')
    await writeFile(join(staging,'_headers'),stagedHeaders)
    await writeFile(join(staging,'index.html'),stagedLanding)
    const finalFiles=await regularFiles(staging)
    if(finalFiles.includes('web/_headers'))fail('Nested generated headers must not be deployed')
    // All other landing files, including privacy/support/platform pages, must be byte-identical.
    for(const rel of siteFiles.filter(p=>!['index.html','_headers','web/index.html'].includes(p)))
      if(sha(await readFile(join(staging,rel)))!==sha(await readFile(join(site,rel))))fail('Landing page changed: '+rel)
    if(await exists(out))fail('Output appeared during staging; choose a fresh directory')
    await rename(staging,out)
    return {out,workerVersion:inventory.version,runtimeFiles:inventory.files.length,siteFiles:finalFiles.length,
      workerSha256,headersSha256,...payload}
  }catch(error){
    await rm(staging,{recursive:true,force:true})
    throw error
  }
}

if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const args=process.argv.slice(2),options={}
  const keys={'--site':'site','--web':'web','--out':'out','--worker-sha256':'workerSha256','--headers-sha256':'headersSha256'}
  try{
    for(let i=0;i<args.length;i++){
      if(args[i]==='--ready'){options.ready=true;continue}
      const key=keys[args[i]]
      if(!key||!args[i+1]||args[i+1].startsWith('--')||Object.hasOwn(options,key))fail('Usage: node tools/assemble-site.mjs --ready --site site --web web/dist --out fresh-directory --worker-sha256 HASH --headers-sha256 HASH')
      options[key]=args[++i]
    }
    if(!options.site||!options.web||!options.out)fail('Missing required site, web or out path')
    console.log(JSON.stringify(await assembleSite(options),null,2))
  }catch(error){console.error(error.message);process.exitCode=1}
}
