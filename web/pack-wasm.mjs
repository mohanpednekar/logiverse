// Package the exact compiler-emitted Swift WASM for static hosts with a 25 MiB file limit.
// gzip -n -9 is deterministic (no filename or timestamp); the browser verifies compressed bytes.
import {readFile,writeFile,unlink} from 'node:fs/promises'
import {resolve} from 'node:path'
import {createHash} from 'node:crypto'
import {gunzipSync} from 'node:zlib'
const root=resolve('dist/engine')
const path=resolve(root,'LogiverseWeb.wasm'),packed=resolve(root,'LogiverseWeb.wasm.gz')
const source=await readFile(path),gzip=await readFile(packed)
const sha=bytes=>createHash('sha256').update(bytes).digest('hex')
if(!source.length||source.length>256*1024*1024)throw Error('Unsupported native WASM size')
const sourceSha256=sha(source),roundTrip=gunzipSync(gzip)
if(!source.equals(roundTrip)||sha(roundTrip)!==sourceSha256)throw Error('Compressed WASM does not match exact native engine')
const maxAsset=25*1024*1024
if(gzip.length<10||gzip[0]!==0x1f||gzip[1]!==0x8b||gzip.readUInt32LE(4)!==0||(gzip[3]&8)!==0)throw Error('Invalid or non-deterministic gzip WASM')
const stride=gzip.length<maxAsset?gzip.length:16*1024*1024
const parts=[]
for(let offset=0;offset<gzip.length;offset+=stride){
  const bytes=gzip.subarray(offset,Math.min(offset+stride,gzip.length))
  if(bytes.length>=maxAsset)throw Error('Static WASM payload part exceeds host limit')
  // Opaque binary names avoid accidental host Content-Encoding treatment; the client decompresses.
  const file='payload-'+String(parts.length).padStart(3,'0')+'.bin'
  await writeFile(resolve(root,file),bytes)
  parts.push({file,bytes:bytes.length,sha256:sha(bytes)})
}
if(parts.length>32)throw Error('WASM packaging exceeds supported payload part count')
const metadata={encoding:'gzip',sourceBytes:source.length,sourceSha256,compressedBytes:gzip.length,parts}
await writeFile(resolve(root,'wasm-payload.json'),JSON.stringify(metadata,null,2)+'\n')
await unlink(path)
await unlink(packed)
console.log('Exact native WASM '+source.length+' bytes · SHA256 '+sourceSha256+'; gzip '+gzip.length+' bytes in '+parts.length+' static asset(s)')
