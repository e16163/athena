// Compare completed Mac runs. No external packages, network calls or score by keyword.
const fs=require('node:fs'), assert=require('node:assert/strict');
const load=file=>JSON.parse(fs.readFileSync(file,'utf8'));
function median(a){
 if (!a.length) return null;
 const b=a.slice().sort((x,y)=>x-y), h=Math.floor(b.length/2);
 return (b[h]+b[Math.floor((b.length-1)/2)])/2;
}
function compare(left,right,other=false){
 const a=left.filter(r=>r[0]==='local'),b=right.filter(r=>r[0]===(other?'local':'system'));
 assert.equal(a.length,18,'Local run incomplete');
 assert.equal(b.length,18,'Comparison run incomplete');
 const kept=[],excluded=[];
 a.forEach((r,i)=>{
   assert.equal(r[1],b[i][1],'Prompt order mismatch');
   const valid=[r,b[i]].every(t=>t[3].trim() && +t[5]>=0 && +t[4]>=+t[5]);
   if(valid && r[2]==='Qwen · offline' && b[i][2]===(other?'Qwen · offline':'On device')) kept.push(i);
   else excluded.push([i,r[2],b[i][2]]);
 });
 assert(kept.length,'No matching text model runs');
 function stats(rows){
   const selected=kept.map(i=>rows[i]),measured=selected.filter(r=>+r[7]>0);
   return {model:selected[0][2],firstMs:median(selected.map(r=>+r[5])),completeMs:median(selected.map(r=>+r[4])),
    outputTokens:median(measured.map(r=>+r[7])),tokensPerSecondIncludingPrompt:median(measured.filter(r=>+r[4]>0).map(r=>1000*r[7]/r[4])),
    cacheHits:selected.filter(r=>r[6]==='hit').length,cacheAttempts:selected.filter(r=>['hit','miss'].includes(r[6])).length};
 }
 return {kept,excluded,left:stats(a),right:stats(b)};
}
module.exports=compare;
if(require.main===module){
 const paths=process.argv.slice(2).filter(x=>x!=='--review');
 const a=load(paths[0]||require('node:os').homedir()+'/Library/Application Support/KythoriChatProbe.json');
 const b=paths[1]?load(paths[1]):a;
 console.log(compare(a,b,!!paths[1]));
 if(process.argv.includes('--review')){
  for(const rows of [a.filter(r=>r[0]==='local'),b.filter(r=>r[0]===(paths[1]?'local':'system'))])
   for(const r of rows) console.log(r[2],r[1],r[3],r.slice(4));
 }
}
