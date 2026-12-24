// Quiz marking, lessons and drawings. Run: node Tests/teaching.cjs
const assert=require('assert'),plan=require('../Tutor.js')
let n=0;const ok=(value,message)=>{n++;assert(value,message)}
const run=(q,h=[],large=true)=>plan(q,h,large)
const quiz=(asked,answer,start='Quiz me on maths')=>run(answer,[start,asked])

for(const [asked,answer,right] of [
 ['Sure! What is 1/2 + 1/4?','3/4',true],['What is 1/2 + 1/4?','0.75',true],['What is 1/2 + 1/4?','2/6',false],
 ['What is 15% of 200?','30',true],['What is 15% of 200?','35',false],['Next, solve x + 5 = 12. What is x?','x = 17',null],
 ['Solve x + 5 = 12','x = 7',true],['Solve x + 5 = 12','x = 17',false],['What is -3 + 5?','-8',false],
 ['Great job! What is **9 x 6**?','54',true],['What is 1/6 + 1/6?','0.33',true],['What is 1/6 + 1/6?','0.3',false]]) {
 const r=quiz(asked,answer)
 ok(!r.tool && r.answering,asked+' '+answer)
 if(right!==null) ok(r.current.includes('so the user is '+(right?'correct':'wrong')),asked+' '+answer+': '+r.current)
}
ok(quiz('Correct! What is the capital of Japan?','Tokyo').check==='What is the capital of Japan?')
ok(plan('Osaka',['Quiz me','What is the capital of Japan?'],true,{answer:'Tokyo',correct:false}).current.includes('right answer is Tokyo, so the user is wrong'))
ok(quiz('Which is a mammal?\nA) Shark\nB) Whale','B').check.includes('B) Whale'))
ok(quiz('What is 1/2 + 1/4?','3/4').check==='' && run('Hello').check==='')
ok(quiz('What is 1/2 + 1/4?',"I don't know").current.includes('stuck on'))
// These are not answers.
for(const q of ['stop','next question please','what is 3/4 + 1/8?','5*6','thanks']) ok(!quiz('What is 1/2 + 1/4?',q).answering,q)
ok(run('5*6',['Quiz me','What is 2+2?']).tool.text==='**30**')
ok(!run('1/2',['Hi','Hello! How can I help?']).answering)
ok(!run('blue',['Paint my room','Which colour?']).answering)
ok(!run('3/4',['Quiz me on maths','What is 1/2 + 1/4?'],false).answering)

// Formatting is asked for on open requests only.
for(const q of ['Explain photosynthesis','How do I change a flat tire?','What are the pros and cons of electric cars?','why is the sky blue']) ok(run(q).current.includes('**bold**'),q)
for(const q of ['Explain why 3/4 is bigger than 2/3','Explain gravity in one sentence','How do you say hello in French?','What is the capital of France?','How many moons does Mars have?','Explain it in plain text','write a poem about rain','explain briefly why ice floats']) ok(!run(q).current.includes('**bold**'),q)
ok(run('Teach me photosynthesis.').current.includes('practice question'))
ok(run('Teach me photosynthesis.',[],false).current.includes('45 words'))
ok(!run('What lesson does The Tortoise and the Hare teach?').current.includes('practice question'))

const drawn=(q,tag)=>{const t=run(q).tool;ok(t && t.text.startsWith(tag),q+' '+JSON.stringify(t))}
drawn('Make a bar chart of 5 apples, 3 pears and 8 plums.','[[bar:apples=5|pears=3|plums=8]]')
drawn('Draw a bar graph of sales: Jan 120, Feb 90, Mar 150.','[[bar:Jan=120|Feb=90|Mar=150]]')
drawn('Make a pie chart of 50% rent, 30% food and 20% fun','[[pie:rent=50|food=30|fun=20]]')
drawn('Graph y = x^2.','[[graph:x^2]]')
drawn('Draw a triangle with sides 5, 3 and 4.','[[triangle:3,4,5]]')
drawn('Draw a circle with diameter 10 cm','[[circle:5]]')
drawn('Draw the vector (3,4).','[[vector:3,4]]\nThe vector (3, 4) has length 5.')
drawn('show me the vector [-1, 2]','[[vector:-1,2]]')
ok(!run('Draw the vector (3,4) added to (1,2)').tool)
drawn('Draw a square with side 3','[[rectangle:3,3]]')
drawn('Draw a triangle with sides 1, 2 and 9','No triangle')
for(const q of ['Draw a conclusion from this','Graph y = alert(x)','Graph y = x.constructor','Draw a circle with radius 0','Make a bar chart of the 5 largest countries by area']) ok(!run(q).tool,q)

const curve=new Function(require('fs').readFileSync(__dirname+'/../Tutor.js','utf8').replace(/if ?\(typeof module.*\n?/,'')+';return curve')()
const at=(f,x)=>+curve(f).split('|').map(p=>p.split(',')).find(p=>+p[0]===x)[1]
for(const [f,x,y] of [['x^2',3,9],['-x^2',3,-9],['2x+1',2,5],['3(x-1)^2',2,3],['x(x+1)',2,6],['2^x',3,8],['2^-x',1,0.5],['sin(x)',0,0],['e^x',1,2.718],['2x^2-3x',2,2],['-2x',1,-2],['1/x',2,0.5],['x*-2',1,-2]]) ok(at(f,x)===y,f+' at '+x+' gave '+at(f,x))
ok(curve('1/x').includes('||') && curve('5')===null && curve('x+')===null && curve('y')===null)
console.log(n+' teaching checks passed')
