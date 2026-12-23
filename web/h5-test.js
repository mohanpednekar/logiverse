// Explicit local test-only setup. No publisher tag ships in the checked-in HTML.
// Google's test mode must never send live ad requests.
export async function loadPrivateH5Test() {
  const publisher=document.querySelector('meta[name="logiverse-h5-test-publisher"]')?.content
  if(!/^ca-pub-\d{16}$/.test(publisher??'')) return null
  if(!['localhost','127.0.0.1'].includes(location.hostname)) return null
  window.adsbygoogle ||= []
  return new Promise(resolve=>{
    const script=document.createElement('script')
    script.async=true
    script.crossOrigin='anonymous'
    script.src=`https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=${publisher}`
    script.dataset.adbreakTest='on'
    let done=false
    const finish=ready=>{if(done)return;done=true;clearTimeout(timer);if(!ready)script.remove();resolve(ready?(options=>window.adsbygoogle.push(options)):null)}
    const timer=setTimeout(()=>finish(false),12000)
    script.onerror=()=>finish(false)
    window.adsbygoogle.push({preloadAdBreaks:'on',sound:'off',onReady:()=>finish(true)})
    document.head.append(script)
  })
}
