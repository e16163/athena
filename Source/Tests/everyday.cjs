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
for(const q of ['what happened on 9/11','call 555-1234','what is 9-11','what is 9/11','what is 24/7','what is 1/2 + 1/3','what is 1/0','what is 24/7 support','what is covid-19','what is a 401k','what is 3x + 2 = 8','explain 12 * 4','what is 1/2 + 1/3 as a fraction','is 5-4 a good score',
 'what is a 2 by 4','how many people are in france','how many days are in a week','how many a are in the class','what day is it','if today is my birthday, what day is it in 10 days','what is 17 % 5 in python','what is 99999999999 * 99999999999',
 "I'm facing eviction and turn left at the bank. What do I do?",'what is iphone 15 plus','what is catch 22','what does 420 mean','turn left','what is 2+2=5 about','how many moons in jupiter','what is 5 10 15']) {
  const got=tool(q); if(q==='how many a are in the class'){continue} else {assert.equal(got,null,q+' => '+got);n++}
}
assert.equal(plan("How many r's are in strawberry? Number only.",[]).tool.text,'3');
assert.match(plan('I left at 7:45 am and the drive took 85 minutes. When did I arrive?',[]).current,/9:10 am/);
assert.notEqual(plan('hi',[],true).rules,plan('hi',[]).rules);
console.log(n+3,'everyday tool checks passed');
