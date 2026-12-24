// Offline sparse centroid model. Training data is hand-authored, never taken from chat.
const fs=require('node:fs'),path=require('node:path');
const rows=[
 ['Earth’s axial tilt changes daylight length and solar angle over its orbit. Northern summer is around June, southern summer around December. Distance to the Sun does not drive seasons.',
 'changing seasons|opposite seasons hemispheres|winter summer reversed|southern summer northern winter|earth seasons sunlight|seasons axial tilt|summer december south|winter june southern hemisphere|seasonal daylight|seasons equator|seasons different countries|seasons earth tilt'],
 ['Sliding both endpoints by the same amount changes only their positions. The difference head minus tail, length and direction all stay identical.',
 'move arrow without turning|slide vector length|move vector|translate arrow|translating vectors|vector starting position|shift both endpoints|arrow direction magnitude|change vector location'],
 ['Linear independence means only the zero coefficients give the zero vector. A nonzero solution to Ax=0 means the columns are dependent. Check pivot columns.',
 'linear independence|linearly independent columns|linearly dependent vectors|independence matrix columns|dependent columns|linear dependence|independent vectors'],
 ['Projection of x onto a nonzero u equals (x dot u)/(u dot u) times u. Residual is perpendicular. For a subspace use an orthonormal basis and sum the projections.',
 'orthogonal projection|project onto vector|projecting vector|projection formula|perpendicular residual|orthogonal projections|project onto subspace'],
 ['An eigenvector v must be nonzero and satisfy Av=lambda v. Zero can be an eigenvalue. In an eigenbasis each coefficient is multiplied by the corresponding eigenvalue to the kth power under A^k.',
 'eigenvectors|eigenvalue|eigenvalues matrix powers|eigenvector definition|diagonalization eigenbasis|eigenvectors eigenvalues|eigenbasis'],
 ['Use a terminating base case and a recursive call with a strictly smaller remaining problem. Check the base case before recursing and trace a small input.',
 'recursive function|recursion|recursive method|recursive calls|recursion java|recurse base case|recursion example'],
 ['In a vacuum all objects near Earth fall with the same gravitational acceleration regardless of mass. Air resistance depends on speed, shape and size.',
 'falling vacuum|heavier fall faster|objects fall mass|feather hammer gravity|free fall acceleration|heavier falling objects|air resistance falling'],
 ['The Moon reflects sunlight. Phases change as the visible fraction of the sunlit half changes with orbital geometry. A lunar eclipse requires a full moon near a node of its tilted orbit, so most full moons miss Earth’s shadow.',
 'moon phases|phases moon|waxing waning|crescent moon|lunar phases|moon shape changes|lunar eclipse shadow'],
 ['Photosynthesis stores light energy in chemical bonds using carbon dioxide and water. Released oxygen comes from splitting water. Plants also respire.',
 'photosynthesis|photosynthesis plants|plants oxygen sunlight|plants produce oxygen|plant photosynthesis|photosynthesis light reactions'],
 ['For independent events multiply probabilities for both. For either event add probabilities and subtract the intersection. Mutually exclusive positive-probability events are not independent.',
 'independent events|mutually exclusive probability|probability independent events|disjoint events|probability intersection|independence probability'],
 ['A correlation can reflect confounding or reverse causation. An association alone cannot establish cause. Compare with a controlled experiment.',
 'correlation causation|correlation imply causation|confounding variables|causation correlation|causal relationship correlation'],
 ['In binary search on sorted input, compare the midpoint and discard the impossible half. Update past the midpoint to ensure termination. Time O(log n).',
 'binary search|binary searching|binary search complexity|binary search algorithm|binary search sorted'],
 ['At constant temperature and amount of ideal gas, pressure times volume is constant. Use absolute pressure, and kelvin for temperature comparisons.',
 'boyles law|gas pressure volume|ideal gas compression|pressure volume constant temperature|boyle gas'],
 ['In ordinary forward time, 60 minutes make one hour. Carry full hours, then wrap the hour at noon or midnight. Keep units consistent.',
 'elapsed time|add minutes|minutes later|travel minutes|trip minutes|minutes arrival|minutes arrive|arrive time']
];
function features(q){
 const words=q.toLowerCase().match(/[a-z]{4,}/g)||[];
 return [...new Set(words.filter(w=>!['what','with','this','that','teach','explain','about','does','please','could','from','without','example','change','changes','when'].includes(w)))];
}
const counts=rows.map(([,phrases])=>{
 const weights={};
 for(const phrase of phrases.split('|'))for(const w of features(phrase))weights[w]=(weights[w]||0)+1;
 return weights
});
const df={};for(const c of counts)for(const w in c)df[w]=(df[w]||0)+1;
const fitted=counts.map((c,i)=>{
 const w=Object.keys(c).map(k=>[k,Math.sqrt(c[k])*Math.log((1+counts.length)/df[k])]);
 const norm=Math.hypot(...w.map(x=>x[1]));
 return [rows[i][0],Object.fromEntries(w.map(([k,v])=>[k,+(v/norm).toFixed(4)]))];
});
function retrieve(q){
 const terms=features(q);
 let best='',score=0,second=0;
 for(const [note,weights] of contexts){
   if(note.startsWith('In binary search') && !/\b(?:binary|hal(?:f|ves?|ving))\b/i.test(q))continue;
   const matches=terms.filter(w=>Object.prototype.hasOwnProperty.call(weights,w));
   // A single ambiguous word such as "binary" or "volume" cannot trigger retrieval.
   const specific=matches.length===1 && /^(seasons|eigenvectors?|eigenvalues?|eigenbasis|photosynthesis|recursion|causation|boyles)$/.test(matches[0]);
   if(matches.length<2 && !specific)continue;
   if(specific && matches[0]==="seasons" && !/\b(earth|winter|summer|spring|countries|australia|canada|south|north|opposite|reversed|climate|sun|hemispheres?|equinox|solstice)\b/i.test(q))continue;
   const s=specific?1:matches.reduce((a,w)=>a+weights[w],0)/Math.sqrt(Math.max(matches.length,1));
   if(s>score){second=score;score=s;best=note}else second=Math.max(second,s);
 }
 return score>=0.35 && score-second>0.09 ? best : '';
}
const p=path.resolve(__dirname,'../Tutor.js');
let src=fs.readFileSync(p,'utf8').split('// BEGIN FITTED CONTEXT')[0].trimEnd();
src=src.replace('const current=earlierContext(q,history)+clockEvidence(q)+hint+', 'const evidence=verified ? "" : retrieve(q);\n    const current=earlierContext(q,history)+clockEvidence(q)+(evidence?"Relevant principle: "+evidence+"\\n":"")+hint+');
fs.writeFileSync(p,src+'\n// BEGIN FITTED CONTEXT\nconst contexts='+JSON.stringify(fitted)+';\n'+features+'\n'+retrieve+'\n');
console.log(rows.length,'topics',rows.reduce((n,r)=>n+r[1].split('|').length,0),'training phrases')
