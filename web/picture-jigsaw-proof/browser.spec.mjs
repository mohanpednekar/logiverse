import {expect,test} from '@playwright/test';

const path='/picture-jigsaw-proof/';
const identities={
  beginner:{recipeVersion:1,difficulty:'beginner',seed:'0'},
  easy:{recipeVersion:1,difficulty:'easy',seed:'18446744073709551615'}
};
const saveKey=level=>'puzzall.picture-jigsaw-proof.v1.'+level;
const status=page=>page.locator('.pc-jigsaw-status');
const piece=(page,id)=>page.getByRole('button',{name:new RegExp('^Piece '+(id+1)+',')});
const cell=(page,move,columns)=>page.getByRole('button',{name:'Row '+(Math.floor(move.cell/columns)+1)+', column '+(move.cell%columns+1)+', empty'});
const raw=(page,level)=>page.evaluate(key=>localStorage.getItem(key),saveKey(level));
const settled=page=>expect(page.locator('.pc-jigsaw')).toHaveAttribute('aria-busy','false');
async function open(page,level){
  await page.goto(path);
  await expect(page.getByText('Shared WASM ready.',{exact:true})).toBeVisible();
  if(level!=='beginner'){
    await page.getByLabel('Level').selectOption(level);
    await page.getByRole('button',{name:'Open puzzle'}).click();
    await expect(page.getByText('Shared WASM ready.',{exact:true})).toBeVisible();
  }
}
// Independent test oracle: instantiate the actual same shared WASM binary,
// obtain public picture metadata, then derive the witness exactly as the
// neutral host proof does. Never invoke any hidden gameplay control.
async function witness(page,level){
  const identity=identities[level];
  return page.evaluate(async identity=>{
    const {init}=await import('/picture-jigsaw-proof/engine/index.js');
    const module=fetch('/picture-jigsaw-proof/engine/PictureJigsawProof.wasm');
    const api=(await init({module,getImports:()=>({})})).exports;
    const wire=fields=>JSON.parse(api.pictureJigsawWireRequest(JSON.stringify({family:'pictureJigsaw',schemaVersion:1,...fields})));
    const board=wire({operation:'generate',...identity});
    if(board.error||!Array.isArray(board.pieces))throw Error('Engine oracle failed');
    const moves=board.pieces.map(p=>({pieceID:p.id,cell:p.imageOrigin.y/board.unitsPerCell*board.columns+
      p.imageOrigin.x/board.unitsPerCell,quarterTurns:(4-p.initialQuarterTurns)%4}));
    const rotated=moves.find(m=>m.quarterTurns!==0)??moves[0];
    const transforms=Array.from({length:4},(_,quarterTurns)=>{
      if(identity.difficulty==='beginner'&&quarterTurns!==0)return null;
      const reply=wire({operation:'presentation',...identity,placements:[],selection:{pieceID:rotated.pieceID,quarterTurns}});
      const pose=reply.presentation.tray.find(x=>x.pieceID===rotated.pieceID).sourceToScene;
      return 'matrix('+['a','b','c','d','tx','ty'].map(k=>pose[k]).join(' ')+')';
    });
    return {columns:board.columns,moves:[rotated,...moves.filter(m=>m.pieceID!==rotated.pieceID)],transforms};
  },identity);
}
async function place(page,move,columns,{keyboard=false}={}){
  const button=piece(page,move.pieceID);
  if(keyboard){await button.focus();await page.keyboard.press('Enter');}
  else await button.tap();
  await settled(page);
  for(let turn=0;turn<move.quarterTurns;turn++){
    await page.getByRole('button',{name:'Rotate clockwise'}).tap();
    await settled(page);
  }
  await cell(page,move,columns).tap();
  await settled(page);
}
const foreignKeys=['puzzall.web.v1','puzzall.web.solo.v1','puzzall.web.internal-puzzles.v1','sutark.web.v1'];
for(const [level,size,scheme] of [['beginner',9,'light'],['easy',16,'dark']]){
  test('picture-jigsaw WASM proof: '+level+' visible complete, replay and restart',async({page})=>{
    await page.emulateMedia({colorScheme:scheme});
    const errors=[];
    page.on('pageerror',e=>errors.push(e.message));
    await open(page,level);
    await expect(status(page)).toContainText('0 of '+size+' pieces placed.');
    await page.evaluate(keys=>keys.forEach(key=>localStorage.setItem(key,'foreign sentinel '+key)),foreignKeys);
    const {columns,moves,transforms}=await witness(page,level);
    expect(moves).toHaveLength(size);
    const move=moves[0], selected=piece(page,move.pieceID);
    await selected.focus();await page.keyboard.press('Enter');await settled(page);
    await expect(selected).toHaveAttribute('aria-pressed','true');
    await expect(selected.locator('image')).toHaveAttribute('transform',transforms[0]);
    const incorrect={...move,cell:(move.cell+1)%size};
    await cell(page,incorrect,columns).tap();await settled(page);
    await expect(status(page)).toHaveText('That piece does not fit there in its current orientation.');
    expect(await raw(page,level)).toBeNull();
    if(level==='easy'){
      expect(move.quarterTurns).toBeGreaterThan(0);
      for(let turn=1;turn<=4;turn++){
        await page.getByRole('button',{name:'Rotate clockwise'}).tap();await settled(page);
        await expect(selected.locator('image')).toHaveAttribute('transform',transforms[turn%4]);
      }
      for(let turn=0;turn<move.quarterTurns;turn++){
        await page.getByRole('button',{name:'Rotate clockwise'}).tap();await settled(page);
      }
    }else await expect(page.getByRole('button',{name:'Rotate clockwise'})).toBeDisabled();
    await cell(page,move,columns).tap();await settled(page);
    await expect(status(page)).toContainText('1 of '+size+' pieces placed.');
    expect(JSON.parse(await raw(page,level))).toEqual([move]);
    await page.reload();
    await expect(status(page)).toContainText('1 of '+size+' pieces placed.');
    await expect(page.getByRole('button',{name:new RegExp('occupied by piece '+(move.pieceID+1)+'$')})).toBeDisabled();
    const undo=page.getByRole('button',{name:'Undo'});
    await undo.focus();await page.keyboard.press('Space');await settled(page);
    await expect(status(page)).toContainText('0 of '+size+' pieces placed.');
    expect(JSON.parse(await raw(page,level))).toEqual([]);
    for(const [i,next] of moves.entries()){
      await place(page,next,columns,{keyboard:i===0});
      if(i+1<size)await expect(status(page)).toContainText((i+1)+' of '+size+' pieces placed.');
    }
    await expect(status(page)).toHaveText('Picture completed.');
    await expect(undo).toBeDisabled();
    const complete=await raw(page,level);
    expect(JSON.parse(complete)).toEqual(moves);
    await page.reload();
    await expect(status(page)).toHaveText('Picture completed.');
    await page.getByRole('button',{name:'Restart puzzle'}).click();
    await page.getByRole('button',{name:'Cancel',exact:true}).click();
    expect(await raw(page,level)).toBe(complete);
    await page.getByRole('button',{name:'Restart puzzle'}).click();
    await page.getByRole('button',{name:'Restart',exact:true}).click();
    await expect(status(page)).toContainText('0 of '+size+' pieces placed.');
    expect(JSON.parse(await raw(page,level))).toEqual([]);
    expect(await page.evaluate(()=>document.documentElement.scrollWidth)).toBe(320);
    expect(await page.evaluate(keys=>keys.map(key=>localStorage.getItem(key)),foreignKeys)).toEqual(foreignKeys.map(key=>'foreign sentinel '+key));
    expect(errors).toEqual([]);
  });
}
test('picture-jigsaw WASM proof: sequential stale tab does not overwrite accepted save',async({context,page})=>{
  await open(page,'beginner');
  const stale=await context.newPage();
  await open(stale,'beginner');
  const {moves,columns}=await witness(page,'beginner');
  await place(page,moves[0],columns);
  const accepted=await raw(page,'beginner');
  expect(JSON.parse(accepted)).toEqual([moves[0]]);
  await place(stale,moves[1],columns);
  await expect(status(stale)).toHaveText('Puzzle unavailable. No new move was saved.');
  expect(await raw(stale,'beginner')).toBe(accepted);
  await stale.reload();
  await expect(status(stale)).toContainText('1 of 9 pieces placed.');
});
