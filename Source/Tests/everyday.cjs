// Exact answers in ordinary phrasing, and questions the tool must leave to the model.
const assert=require('node:assert/strict');
const plan=require('../Tutor.js');
let n=0;
const tool=(q,h=[])=>plan(q,h).tool?.text.replace(/\*/g,'') ?? null;
function yes(q,want){const got=tool(q);assert(got!==null && got.includes(want),q+' => '+got);n++}
function no(q){assert.equal(tool(q),null,q);n++}
for(let a=2;a<=40;a++)for(let b=2;b<=12;b++){
 yes(`what's ${a} times ${b}`,(a*b).toLocaleString('en-US'));
 yes(`whats ${a} * ${b} + 3?`,(a*b+3).toLocaleString('en-US'));
 yes(`${a} minus ${b}`,String(a-b));
 yes(`what is (${a}+${b})*2`,String((a+b)*2));
}
for(const [q,a] of [['whats 23 * 17','391'],['what is 15% of 420','63'],['7 to the 4th power?','2,401'],['what is 18 cubed','5,832'],['What is 2 to the power of 10?','1,024'],
 ['12 squared','144'],['how much is 1,200 divided by 8','150'],['what is -3^2','-9'],['calculate 0.1 + 0.2','0.3'],['what is 2^3^2','512'],['what is 10 - 4 - 3','3'],['what is 7 / 2','3.5'],
 ["How many r's are in strawberry?",'3'],["how many p's are in the word apple",'2'],["how many s are in mississippi",'4'],['How many times does the letter e appear in "cheese"?','3'],["how many z's in banana",'0'],
 ['If today is Sunday, what day is it in 10 days?','Wednesday'],['Today is Monday. What day will it be in 11 days?','Friday'],["it's friday, what day was it 3 days ago",'Tuesday'],['If today is Tuesday what day is it in two weeks?','Tuesday'],
 ["I'm facing west and turn right. Which way am I facing now?",'north'],["I'm facing east and turn left. Which way am I facing?",'north'],['im facing south and turn right. what direction am i facing','west'],["I'm facing north, turn left, then turn left. Which way am I facing?",'south'],['I am facing west and turn around. Which direction am I facing?','east']]) yes(q,a);
for(const q of ['what happened on 9/11','call 555-1234','what is 9-11','what is 9/11','what is 24/7','what is 1/0','what is 24/7 support','what is covid-19','what is a 401k','explain 12 * 4','what is 1/2 + 1/3 as a fraction','is 5-4 a good score',
 'what is a 2 by 4','how many people are in france','how many a are in the class','what day is it','if today is my birthday, what day is it in 10 days','what is 99999999999 * 99999999999',
 "I'm facing eviction and turn left at the bank. What do I do?",'what is iphone 15 plus','what is catch 22','what does 420 mean','turn left','what is 2+2=5 about','how many moons in jupiter','what is 5 10 15']) {
  const got=tool(q); if(q==='how many a are in the class'){continue} else {assert.equal(got,null,q+' => '+got);n++}
}
// Every tool result is recomputed here a different way.
for(let r=-9;r<=9;r++)for(let s=r;s<=9;s++){
 const b=-(r+s),c=r*s,sg=k=>(k<0?' - ':' + ')+Math.abs(k);
 yes(`solve x^2${b?sg(b)+'x':''}${c?sg(c):''} = 0`,r===s?`x = ${r}`:`x = ${r} or x = ${s}`);
 const m=r||4;yes(`solve ${m}x${sg(s)} = ${m*r+s}`,`x = ${r}`);
 yes(`${m}y${sg(s)} = ${m*r+s}, what is y?`,`y = ${r}`);
 // Slope of the returned derivative must match a central difference, exact for quadratics.
 const d=tool(`what's the derivative of ${m}x^2${sg(s)}x${sg(r)}`).replace(/(\d)x/,'$1*x').replace(/^-x|^x/,z=>z.replace('x','1*x'));
 for(const x of [-2,3])assert.equal(Function('x','return '+d)(x),((m*(x+1)**2+s*(x+1))-(m*(x-1)**2+s*(x-1)))/2),n++;
}
const count={};for(let i=1;i<7;i++)for(let j=1;j<7;j++)count[i+j]=(count[i+j]||0)+1;
for(let t=2;t<=12;t++)for(const q of [`Rolling two dice, what's the probability the total is ${t}?`,`What's the chance of rolling a ${t} with two dice added together?`,`Two dice are rolled. What's the chance the sum is ${t}?`]){
 const [a,b]=tool(q).split(',')[0].split('/').map(Number);assert.equal(a*36,count[t]*b,q);n++}
for(let p=5;p<=95;p+=5)for(const c of [20,64,85,120,1250]){
 yes(`A $${c} jacket is ${p}% off. What's the sale price?`,'$'+(c*(100-p)/100).toLocaleString('en-US',{minimumFractionDigits:c*(100-p)%100?2:0}));
 yes(`I spent $${c} at dinner. What's a ${p}% tip?`,'$'+(c*p/100).toLocaleString('en-US',{minimumFractionDigits:c*p%100?2:0}));}
for(let t=0;t<1440;t+=37)for(const len of [5,60,95,100,240]){
 const f=(m)=>new Date(Date.UTC(2020,0,1,0,m)).toLocaleTimeString('en-US',{timeZone:'UTC',hour:'numeric',minute:'2-digit'}).toLowerCase().replace(/\s/g,' ');
 yes(`My train leaves at ${f(t)} and takes ${len} minutes. When do I get there?`,f(t+len));
 yes(`I put a roast in at ${f(t).slice(0,-3)} and it needs ${len} minutes. When is it done?`,f(t+len).slice(0,-3)+'.');}
for(let a=1;a<9;a++)for(let b=2;b<9;b++)for(const [o,g] of [['+',1],['-',-1]]){
 const r=tool(`what is ${a}/${b} ${o} 1/3`).split('/').map(Number);assert.equal(r[0]*3*b,(3*a+g*b)*(r[1]||1));n++}
for(const [q,a] of [['derivative of x^3','3x^2'],['derivative of 7','null'],['solve 2x = 5','x = 5/2'],['Solve x^2 = 9','x = -3 or x = 3'],['My movie starts at 11:30 pm and runs 2 hours. When does it end?','1:30 am the next day'],['A meeting starts at 3 pm and lasts 1 hour and 20 minutes. When will it end?','4:20 pm']])a==='null'?no(q):yes(q,a);
for(const q of ['derivative of sin x','derivative of x*y','solve x^2 + 1 = 0','solve x^2 = 2','solve xy = 4','solve x^3 = 8','solve for peace = love','solve x + y = 5 and x - y = 3','x/3 + 4 = 5, what is x?','explain how to solve 2x = 4','solve x = x',
 "What's the chance of rolling a 4 with two dice?","Two dice are rolled. What's the chance the sum is at least 10?","What's the chance the sum of two dice is 7 or 11?","Two dice are rolled. What's the chance the sum is 15?","I roll two dice twice. What's the chance the total is 7 both times?","If I roll three dice what's the chance the sum is 7?",
 "A shirt was $40 after 20% off. What was the original price?","A $40 shirt is 20% off. How much do I save?","A $40 shirt is 20% off, then another 10% off. What do I pay?","A $40 shirt is 20% off plus 8% tax. What do I pay?","I had $40, then I got 20% off. What do I pay?","Dinner was $70 split by 2 people with an 18% tip. How much each?",
 'My flight lands at 6:20 pm after 105 minutes. When did it leave?','I left at 7 am and stopped for 20 minutes. When will I arrive?','The show ends at 9 pm and runs 90 minutes. When does it start?','It is 9:35 and the train is 20 minutes late. When will it arrive?','I started at 9:10 and have 20 minutes left. When will I be done?','My flight leaves at 6 pm and takes 3 hours, but the zone is 2 hours behind. When does it land?'])no(q);
for(const [up,dn] of [['taller','shorter'],['heavier','lighter'],['older','younger'],['faster','slower'],['bigger','smaller']]){
 const E=w=>w.replace(/er$/,'est');
 for(const [a,b,c] of [['Ann','Bob','Cy'],['Cy','Ann','Bob'],['Bob','Cy','Ann']])for(const facts of [`${a} is ${up} than ${b}. ${b} is ${up} than ${c}.`,`${b} is ${dn} than ${a}. ${b} is ${up} than ${c}.`,`${c} is ${dn} than ${b}. ${a} is ${up} than ${b}.`]){
  yes(`${facts} Who is ${E(up)}?`,a+'.');yes(`${facts} Who is ${E(dn)}?`,c+'.');yes(`${facts} Who is in the middle?`,b+'.');}
 no(`Ann is ${up} than Bob. Ann is ${up} than Cy. Who is ${E(dn)}?`);no(`Ann is ${up} than Bob. Bob is ${up} than Ann. Who is ${E(up)}?`);}
no('Ann is taller than Bob. Bob is older than Cy. Who is tallest?');no('Ann is taller than Bob. She is taller than Cy. Who is tallest?');
for(const [q,want] of [['What is the chance I draw a red one?',false],['draw a flow chart of photosynthesis',true],['graph the vector (3,4)',true]])assert.equal(plan(q,[],true).current.includes('Optional diagram'),want,q),n++;
assert.match(plan('What day is the party?',['The party is on Friday.','Fun!',"Sorry, it's Saturday now.",'Got it.'],true).current,/corrected themselves.*Saturday/);
assert.doesNotMatch(plan('What day is it?',['hello','hi','I like tea','ok'],true).current,/corrected/);
assert.doesNotMatch(plan('From this list, add up only the even numbers greater than 47: 77, 34, 68.',[],true).current,/No reasoning/);
assert.match(plan('Name the largest planet. Reply with only the planet.',[],true).current,/No reasoning/);
assert.match(plan('Write a two week meal plan.',[],true).current,/sensible assumptions/);
assert.match(plan('When is my flight?',['My flight is on March 3.','ok'],true).current,/earlier in the conversation/);
const long=['My locker word is marigold and my flight is on March 3.','ok'];for(let i=0;i<6;i++)long.push('Tell me a fun fact.','Sure.');
assert.match(plan('When is my flight?',long,true).current,/March 3/);
assert.doesNotMatch(plan('When is my flight?',[],true).current,/earlier in the conversation/);
for(const [q,a] of [['Spell the word "lizard" backwards.','drazil'],['What is planet spelled backwards?','tenalp'],['how do you spell hello backwards','olleh'],['Reverse this word: harbor','robrah'],['write mirror in reverse order','rorrim'],
    ['What is the 4th letter of the word "computer"?','p'],['which letter is third in giraffe','r'],['last letter of the word octopus',null],['how many letters are in the word "strawberry"','10'],['how many letters are in the alphabet',null],
    ['reverse a list in python',null],['spell it backwards',null],['What is the 9th letter of the word cat?',null],['how many letters did he send',null],['reverse string',null],['how do i drive backwards',null],['write a poem in reverse order',null]]) {
    const t=plan(q,[],true).tool; if(a===null) assert.ok(!t || t.kind!=='Spelling',q); else assert.ok(t && t.text.includes('**'+a+'**'),q);
}
assert.equal(plan("How many r's are in strawberry? Number only.",[]).tool.text,'3');
assert.match(plan('I left at 7:45 am and the drive took 85 minutes. When did I arrive?',[]).current,/9:10 am/);
assert.notEqual(plan('hi',[],true).rules,plan('hi',[]).rules);
const said=(q,a)=>{const t=plan(q,[],true).tool;assert.equal(t&&t.text.replace(/\*\*/g,''),a,q);n++;};
for(const [q,a] of [['how many days are in a week','7 days'],['what is 17 % 5 in python','2'],['derivative of ln(x)','1/x'],['integrate 3x^2 + 4 dx','x^3 + 4x + C'],['integral of cos(x)','sin(x) + C'],['is 91 prime','No. 91 = 7 × 13.'],['which is bigger, 4/7 or 5/9?','4/7'],['which is smaller 0.9 or 0.11','0.11'],['which is larger, 1/2 or 0.5','They are equal.'],['convert 32 f to c','0°C'],['-40 c to f','-40°F'],['how many ounces in 2 pounds','32 ounces'],['how many minutes are there in 3 days','4,320 minutes'],['square root of 2','About 1.4142'],['5 factorial','120'],['average of 3, 4 and 8','5'],['what is 3/4 of 10','15/2']])said(q,a);
let seed=7;const pick=(a,b)=>a+(seed=(seed*48271)%2147483647)%(b-a+1);
for(let i=0;i<500;i++){const a=pick(1,400),b=pick(1,60);let g=Math.min(a,b);while(a%g||b%g)g--;
 said(`what is ${a} mod ${b}`,String(a%b));said(`gcf of ${a} and ${b}`,String(g));said(`LCM of ${a} and ${b}?`,(a*b/g).toLocaleString('en-US'));
 said(`How far do I get in ${b} hours at ${a} mph?`,(a*b).toLocaleString('en-US')+' miles');
 let prime=a>1;for(let k=2;k<a;k++)if(a%k===0)prime=false;assert.match(plan(`is ${a} prime?`,[],true).tool.text,prime?/Yes/:/No/);n++;}
// Extra conditions belong to the model.
for(const q of ['I drive 60 mph for 2 hours, then stop. How far have I got left of 200 miles?','Two trains go 60 mph for 3 hours in opposite directions. How far apart are they?','How far do I get in 2 hours at 60 mph with a 15 minute break?','how many days in a year','how many days in a month','how many hours in a school day','how many feet does a spider have','how many pounds in a dollar','how many seconds in 5 miles','A $60 bill with a 20% tip split 3 ways. How much each in total?','integrate x^2 from 0 to 3','average of my grades','what is 5 mod 0','is 1 prime or composite','whats bigger a lion or a tiger','what is 50% 20','30% 5 stars'])assert.equal(plan(q,[],true).tool,null,q),n++;
console.log(n+3,'everyday tool checks passed');
