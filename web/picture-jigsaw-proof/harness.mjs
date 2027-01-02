import {init} from './engine/index.js';
import {createPictureJigsawController} from './shared/controller.mjs';
import {mountPictureJigsaw} from './shared/view.mjs';
import {createProofStore} from './store.mjs';

const level = ['beginner','easy'].includes(new URL(location.href).searchParams.get('level'))
  ? new URL(location.href).searchParams.get('level') : 'beginner';
const identity={recipeVersion:1,difficulty:level,seed:level==='beginner'?'0':'18446744073709551615'};
const keys={family:'pictureJigsaw',schemaVersion:1,...identity};
const saveKey='puzzall.picture-jigsaw-proof.v1.'+level;
const status=document.getElementById('load-status'), root=document.getElementById('fixture');
const restart=document.getElementById('restart'), dialog=document.getElementById('restart-dialog');
const levelSelect=document.getElementById('level');
levelSelect.value=level;
document.getElementById('level-form').addEventListener('submit',event=>{
  event.preventDefault();
  const next=new URL(location.href);
  next.searchParams.set('level',levelSelect.value);
  location.assign(next);
});

let controller, request, store;
try{
  const response=await fetch('./engine/PictureJigsawProof.wasm');
  if(!response.ok)throw Error('Missing WASM fixture');
  const api=(await init({module:Promise.resolve(response),getImports:()=>({})})).exports;
  if(typeof api.pictureJigsawWireRequest!=='function')throw Error('Missing BridgeJS export');
  request=text=>api.pictureJigsawWireRequest(text);
  store=createProofStore(localStorage,saveKey);
  controller=createPictureJigsawController({identity,placements:store.placements,request,commit:store.commit});
  const view=mountPictureJigsaw({root,controller,imageURL:'./image.svg',
    imageDescription:'Blue, gold, pink and green geometric shapes'});
  await view.ready;
  if(!controller.current)throw Error('Unable to replay isolated history');
  status.textContent='Shared WASM ready.';
  restart.disabled=false;
}catch{
  status.textContent='Fixture unavailable. Existing isolated progress is unchanged.';
}
restart.addEventListener('click',()=>{
  if(controller?.current&&root.querySelector('[aria-busy=true]')===null){
    dialog.returnValue='cancel';dialog.showModal();
  }
});
dialog.addEventListener('close',async()=>{
  if(dialog.returnValue!=='restart'||!controller?.current)return;
  restart.disabled=true;root.inert=true;
  try{
    const previous=controller.placements;
    const raw=await request(JSON.stringify({...keys,operation:'restart',placements:previous}));
    const reply=JSON.parse(raw);
    if(Object.entries(keys).some(([key,value])=>reply[key]!==value)||reply.error||
       !Array.isArray(reply.placements)||reply.placements.length!==0||reply.solved!==false)
      throw Error('Invalid engine restart response');
    // Ensure empty history also replays before replacing the isolated save.
    const projected=JSON.parse(await request(JSON.stringify({...keys,operation:'presentation',placements:reply.placements,selection:null})));
    if(Object.entries(keys).some(([key,value])=>projected[key]!==value)||projected.error||
       !projected.presentation||projected.presentation.solved!==false||projected.presentation.placed?.length!==0)
      throw Error('Invalid restart projection');
    store.commit(reply.placements,previous);
    location.reload();
  }catch{
    status.textContent='Restart unavailable. Existing isolated progress is unchanged.';
    restart.disabled=false;root.inert=false;
  }
});
