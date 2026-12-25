const assert=require('node:assert/strict'),fs=require('node:fs'),compare=require('./chat-report.cjs');
const cases=JSON.parse(fs.readFileSync(__dirname+'/ChatProbe.swift','utf8').split('let cases=')[1].split('var rows')[0].trim()).flat();
assert.equal(cases.length,18);
function measure(plan){
 const prompts=cases.map(q=>plan(q,[]));
 return {characters:prompts.reduce((n,p)=>n+p.rules.length+p.current.length,0),systems:new Set(prompts.map(p=>p.rules)).size};
}
const current=measure(require('../Tutor.js'));
console.log('18 independent prompts, JS string lengths',current);
if(process.argv[2])console.log('Baseline',measure(require(require('node:path').resolve(process.argv[2]))));
assert.equal(current.systems,1);
// 7188 with the current rules. Shorter wordings scored worse in Tests/AppEval.
assert(current.characters<7300);
// Synthetic fixtures validate reporting only. No model is invoked here.
const rows=['local','system'].flatMap(id=>cases.map((q,i)=>[id,q,i===0?'vision':i===11||i===12?'lookup':id==='local'?'Qwen · offline':'On device','response','500','100',i===2?'hit':'miss','20']));
const r=compare(rows,rows);
assert.equal(r.kept.length,15);
assert.equal(r.left.cacheHits,1);
assert.equal(r.left.tokensPerSecondIncludingPrompt,40);
assert.equal(r.right.completeMs,500);
assert.throws(()=>compare(rows.slice(1),rows));
const missing=rows.map(r=>r.slice()); missing[2][5]='-';
assert.equal(compare(missing,rows,true).kept.length,14);
const shifted=rows.map(r=>r.slice());shifted[4][1]='wrong question';
assert.throws(()=>compare(rows,shifted,true));
console.log('Latency report fixtures passed');
