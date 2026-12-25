// Load only the exact compressed Swift/WASM payload. The build proves its uncompressed
// SHA-256 matches the compiler output; each downloaded compressed part is verified before
// native gzip stream decompression. No second raw WASM download or backend.
const limit=25*1024*1024
const sha=async bytes=>Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),v=>v.toString(16).padStart(2,'0')).join('')
const isHash=value=>typeof value==='string'&&/^[a-f0-9]{64}$/.test(value)
export async function loadWasm(){
  if(typeof DecompressionStream!=='function')throw Error('This browser cannot load the compressed game engine. Update your browser.')
  const manifestURL=new URL('./engine/wasm-payload.json',import.meta.url)
  const response=await fetch(manifestURL)
  if(!response.ok)throw Error('Game engine payload unavailable')
  const metadata=await response.json()
  if(metadata?.encoding!=='gzip'||!isHash(metadata.sourceSha256)||
    !Number.isSafeInteger(metadata.sourceBytes)||metadata.sourceBytes<=0||metadata.sourceBytes>256*1024*1024||
    !Number.isSafeInteger(metadata.compressedBytes)||metadata.compressedBytes<=0||metadata.compressedBytes>256*1024*1024||
    !Array.isArray(metadata.parts)||metadata.parts.length<1||metadata.parts.length>32||
    !metadata.parts.every((p,index)=>p?.file==='payload-'+String(index).padStart(3,'0')+'.bin'&&
      Number.isSafeInteger(p.bytes)&&p.bytes>0&&p.bytes<limit&&isHash(p.sha256))||
    metadata.parts.reduce((n,p)=>n+p.bytes,0)!==metadata.compressedBytes)throw Error('Invalid game engine payload inventory')
  let index=0,expanded=0
  const verified=new ReadableStream({
    async pull(controller){
      if(index>=metadata.parts.length){controller.close();return}
      const position=index++,part=metadata.parts[position]
      const result=await fetch(new URL('payload-'+String(position).padStart(3,'0')+'.bin',manifestURL))
      if(!result.ok)throw Error('Game engine payload unavailable')
      const bytes=new Uint8Array(await result.arrayBuffer())
      if(bytes.length!==part.bytes||await sha(bytes)!==part.sha256)throw Error('Game engine payload failed integrity check')
      controller.enqueue(bytes)
    }
  })
  const decoded=verified.pipeThrough(new DecompressionStream('gzip')).pipeThrough(new TransformStream({
    transform(chunk,controller){
      expanded+=chunk.byteLength
      if(expanded>metadata.sourceBytes)throw Error('Invalid expanded game engine size')
      controller.enqueue(chunk)
    },
    flush(){if(expanded!==metadata.sourceBytes)throw Error('Incomplete expanded game engine')}
  }))
  return new Response(decoded,{headers:{'Content-Type':'application/wasm'}})
}
