const assert=require('node:assert/strict')
const plan=require('../Tutor.js')
let checks=0
function ok(v,label){assert.ok(v,label);checks++}
for(const q of ['teach me linear lagrbra','Teach me linear algebra','I want to learn linear algebra','teach me linear alg','TEACH ME LINEAR ALGERBA']){
 const r=plan(q,[])
 ok(r.rules.includes('Start teaching')&&r.prompt.includes('linear algebra')&&r.fallback.includes('[[vector:3,2]]'),q)
}
for(const q of ['explain vectors','what are vectors?','teach me about a vector','Explain vectors please']){
 const r=plan(q,[])
 ok(r.fallback.includes('sqrt') && r.fallback.includes('Try it'),q)
}
for(const q of ['explain disease vectors','what is a vector space','help me debug this program','teach me chemistry','teach me about eigenvectors','explain vector graphics']){
 const r=plan(q,[])
 ok(!r.fallback && r.prompt.endsWith(q),q)
}
let h=['teach me linear algebra']
h.push(plan(h[0],[]).fallback)
ok(plan('why?',h).prompt.includes('where would that walk end'),'context')
for(const [answer,needle] of [['(4,6)','A vector describes'],['10','Combine two'],['(3, 5)','A matrix'],['(5,7)','another example']]){
 const bad=plan('99',h).fallback
 ok(!bad.includes('Exactly')&&bad.includes('check it'),'corrective feedback')
 const r=plan(answer,h)
 ok(r.fallback.includes('Exactly')&&r.fallback.includes(needle),needle)
 h.push(answer,r.fallback)
}
for(let x=-20;x<=20;x++)for(let y=-20;y<=20;y++){
 const r=plan('find the length of ('+x+','+y+')',[])
 ok(r.fallback.includes('[[vector:'+x+','+y+']]') && r.fallback.includes('\\sqrt{'+(x**2+y**2)+'}'),'norm')
 const dot=plan('dot product of ('+x+','+y+') and ('+y+','+(-x)+')',[])
 ok(dot.fallback.endsWith('=0$$'),'orthogonality')
 const b=plan('dot product of ('+x+','+y+') and (5,-2)',[])
 ok(b.fallback.endsWith('='+ (x*5-y*2)+'$$'),'dot')
}
for(const q of ["If I leave at 1:45 and travel 50 minutes, when do I arrive?","Turn my notes into a poem","What happened at the battle of Hastings?","Why is there a rainbow?","Please translate hello into French","Write a Java program to reverse an array"]){
 const r=plan(q,["I like red.","Here are suggestions"])
 ok(!r.rules.includes('[[flow:') && !r.rules.includes('LaTeX') && !r.fallback && r.current.endsWith(q) && !r.current.includes("I like red."),q)
}
const many=["The robotics team calls our claw Juniper.","OK.",...Array(8).fill("unrelated")];
ok(plan("Do you remember the robotics team name?",many).current.includes("Juniper"),"earlier turn")
ok(!plan("Write a haiku",many).current.includes("Juniper"),"irrelevant history")
ok(!plan("Remember the robotics team?",[]).current.includes("Juniper"),"chat boundaries")
ok(plan("Teach me linear algebra",[]).rules===plan("Wait, why?",many).rules,"stable system")
ok(plan("Explain vectors",[]).current.length<500,"avoid full exercise")
ok(plan("show a diagram",[]).current.includes("[[flow:"),"diagram format")
for (const q of ["hello hru","how's it going?","where is hangry joes originally from","Write a birthday wish","Where was LEGO founded?"]) {
 const r=plan(q,[])
 ok(!/offline|no internet|cannot access/i.test(r.rules+r.current) && r.current.endsWith(q) && !r.fallback,q)
}
ok(plan("why?",["hello","hi"]).prompt.includes("User: hello\nAssistant: hi"),"general role history")
for(const q of ["Capital of Chile? One word.","Reply with JSON only.","Is it vegan? Yes or no.", "Return a digit."]) {
 const r=plan(q,[])
 ok(r.compact && r.rules!==plan("hi",[]).rules && r.current.endsWith(q),q)
}
for(const q of ["Explain how a motor works","Give one word and explain why","Tell me about your day","Please explain yes or no and explain why"]) {
 ok(!plan(q,[]).compact,q)
}
ok(plan("Give me an example",["Give only the number","2"]).rules===plan("Hi",[]).rules,"compact mode must not stick")
console.log(checks,'passed')
