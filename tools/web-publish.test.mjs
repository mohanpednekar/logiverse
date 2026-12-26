import test from 'node:test'
import assert from 'node:assert/strict'
import {mkdtempSync,mkdirSync,writeFileSync,readFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join} from 'node:path'
import {fileURLToPath} from 'node:url'
import {execFileSync,spawnSync} from 'node:child_process'
const script=fileURLToPath(new URL('./publish-web-branch.sh',import.meta.url))
const flags={releasedCatalogue:'releasedKindsV1',devMode:false,internalPuzzles:false,mockPurchases:false,livePurchases:false,testAds:false,liveAds:false,rankedCompetition:false,localLeaguePractice:true,nativeSync:false}
test('publishes generated hosting branch, updates it non-destructively, rejects internal and stale releases',()=>{
 const dir=mkdtempSync(join(tmpdir(),'logiverse-web-publish-')),repo=join(dir,'repo'),origin=join(dir,'origin.git'),site=join(dir,'site')
 const git=(...args)=>execFileSync('git',args,{cwd:repo,encoding:'utf8',stdio:['ignore','pipe','pipe']}).trim()
 try{
  mkdirSync(repo);mkdirSync(site);mkdirSync(join(site,'web'))
  execFileSync('git',['init','--bare',origin],{stdio:'ignore'})
  git('init','-b','main');git('config','user.name','Test');git('config','user.email','test@example.com');git('remote','add','origin',origin)
  writeFileSync(join(repo,'source.txt'),'source 1');git('add','.');git('commit','-m','first');let first=git('rev-parse','HEAD');git('push','origin','main')
  const setup=(sha,features=flags)=>{writeFileSync(join(site,'index.html'),'landing '+sha);writeFileSync(join(site,'_headers'),'safe');writeFileSync(join(site,'web/service-worker.js'),'worker');writeFileSync(join(site,'web/release-features.json'),JSON.stringify({profile:'beta',sourceSha:sha,features}))}
  const publish=(sha)=>spawnSync('bash',[script,site,sha],{cwd:repo,encoding:'utf8'})
  setup(first,{...flags,internalPuzzles:true});assert.notEqual(publish(first).status,0);assert.equal(git('ls-remote','origin','refs/heads/web-public'),'')
  setup(first);let r=publish(first);assert.equal(r.status,0,r.stderr+r.stdout);git('fetch','origin','web-public');let deployed=git('rev-parse','FETCH_HEAD');assert.match(git('show','FETCH_HEAD:public/index.html'),new RegExp(first));assert.equal(git('ls-tree','--name-only','FETCH_HEAD'),'public');assert.equal(git('rev-parse','HEAD'),first)
  assert.equal(publish(first).status,0);assert.match(git('ls-remote','origin','refs/heads/web-public'),new RegExp(deployed))
  writeFileSync(join(repo,'source.txt'),'source 2');git('add','.');git('commit','-m','second');const second=git('rev-parse','HEAD');git('push','origin','main')
  setup(second);r=publish(second);assert.equal(r.status,0,r.stderr+r.stdout);git('fetch','origin','web-public');assert.match(git('show','FETCH_HEAD:public/index.html'),new RegExp(second));assert.equal(git('rev-parse','FETCH_HEAD^'),deployed);let latest=git('rev-parse','FETCH_HEAD')
  git('checkout','--detach',first);setup(first);r=publish(first);assert.equal(r.status,0,r.stderr+r.stdout);assert.match(r.stdout,/newer checked release/);assert.match(git('ls-remote','origin','refs/heads/web-public'),new RegExp(latest));assert.equal(readFileSync(join(repo,'source.txt'),'utf8'),'source 1')

  // A branch disguised with a real source SHA but unrelated files or changed flags is never overwritten.
  git('checkout','--detach',latest);writeFileSync(join(repo,'unrelated.txt'),'keep');git('add','.');git('commit','-m','unexpected root');git('push','origin','HEAD:refs/heads/web-public');const unrelated=git('rev-parse','HEAD')
  git('checkout','--detach',second);setup(second);r=publish(second);assert.notEqual(r.status,0);assert.match(r.stderr,/Unrecognized hosting branch root/);assert.match(git('ls-remote','origin','refs/heads/web-public'),new RegExp(unrelated))
  git('checkout','--detach',unrelated);git('rm','unrelated.txt');writeFileSync(join(repo,'public/web/release-features.json'),JSON.stringify({profile:'beta',sourceSha:second,features:{...flags,livePurchases:true}}));git('add','.');git('commit','-m','unsafe previous metadata');git('push','origin','HEAD:refs/heads/web-public');const unsafe=git('rev-parse','HEAD')
  git('checkout','--detach',second);setup(second);r=publish(second);assert.notEqual(r.status,0);assert.match(git('ls-remote','origin','refs/heads/web-public'),new RegExp(unsafe))
 }finally{rmSync(dir,{recursive:true,force:true})}
})
