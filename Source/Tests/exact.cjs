const assert=require('node:assert/strict');
const plan=require('../Tutor.js');
let n=0;
function check(q,expected){
 const out=plan(q,[]).tool;
 assert.equal(out?.text??null,expected===null?null:String(expected),q);
 n++;
}
for(let a=1;a<=20;a++)for(let b=1;b<=10;b++){
 const x=a-2*b;
 check('Solve '+a+'z+'+b+' = '+(a*x+b)+'. Number only.',x);
 check('Find n when '+b+' + '+a+'n = '+(a*x+b)+'. Digits only.',x);
 check('Solve for z: '+b+'(z - '+a+') = '+a*b+'. Number only.',2*a);
 check('I was ranked '+a+'. I dropped '+b+' spots. New position? Number only.',a+b);
 check('I had '+a+' coins, spent '+b+' and gained 2. Number only.',a-b+2);
 check('Sort '+a+',-'+b+','+b+' in descending order. No spaces. Nothing else.',[a,-b,b].sort((x,y)=>y-x).join(','));
}
for(const text of ['3x=2','x+1=x','x^2=9','5(x+1)=3y','1/0=x','calc(3)=x','I had 8 books, sold half','2x+3=15 and explain why','I was ranked 1. I climbed 3 spots. New rank?','I had 7 apples and 2 pears','The answer is 10','Sort 4,3 by word length','I have 3, spend 5 dollars on a book.','9007199254740992x=3','x*x=4'])check(text+' Number only.',null);
for(let a=1;a<=70;a++) {
 check("Convert GAME to lowercase. Result only.","game");
 check("Keep just the digits from D"+a+"W. Digits only.",a);
 check("I had "+a+" tickets, gave 7 and received 12. How many remain? Number only.",a+5);
 check("What value of k makes 5k - 2 equal "+(5*a-2)+"? Number only.",a);
 check("Evaluate "+(-a)+" // 4 in Python. Output only the number.",Math.floor(-a/4));
 check("Today is Sunday. What day is "+a+" days later? One word.",["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"][a%7]);
}
check("How many apples remain if I have 12 oranges, spend 7? Digits only.",null);
check("What value of y makes 2x + 1 equal 3? Number only.",null);
check("Extract digits from 009Z. Digits only.","009");
check("What is the value of 7 // 0 in Python? One number.",null);
console.log(n,'exact tool checks passed');
