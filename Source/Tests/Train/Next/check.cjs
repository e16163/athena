const plan=require('../../../Tutor.js'),assert=require('node:assert/strict')
let total=0
function test(question,expected){
 const a=plan(question,[],true).tool?.text??null
 if(expected===null)assert.equal(a,null,question)
 else assert.equal(a,expected,question)
 total++
}
for(let i=1;i<40;i++){
 for(let j=1;j<9;j++){
  let t=3;
  for(let a=0;a<i;a++)for(let b=a;b<i;b++)if((a+b)%j!==0)t+=j
  test('What does this print?\nz = 3\nfor a in range('+i+'):\n    for b in range(a,'+i+'):\n        if (a+b) % '+j+' == 0:\n            continue\n        z += '+j+'\nprint(z)',String(t))
  test('Solve for a and b: 2a - b = '+(2*i-j)+' and a + b = '+(i+j)+'. What is a?', 'a = '+i+', b = '+j)
  test('Add the odd numbers here: '+i+', '+j,(i%2||j%2)?[i,j].filter(x=>x%2).join(' + ')+' = **'+((i%2?i:0)+(j%2?j:0))+'**':'No values match. The sum is 0.')
 }
}
test('1 day after February 28, 2024','Thursday, February 29, 2024')
test('What date is 3 days before March 2, 2023?', 'Monday, February 27, 2023')
test('All pups are dogs. No dogs are cats. Could any pups be cats?', 'No. The stated conditions rule out that overlap.')
test('Some dogs are friendly. Some friendly are cats. Does it follow that some dogs are cats?', 'No. The premises can all hold while the conclusion is false.')
for(const q of ['1 day after February 29, 2023','3 business days from May 7, 2024','10 days from July 1, 2027 excluding Sundays','x=0\nfor n in range(9999999999):\n    x+=1\nprint(x)','import time\nprint(time)','def f(x): return f(x). What is f(5)?','z=3\nz+=x\nprint(z)','All a are b. Some a are not b. Could any a be b?','Solve for a and b: a+b=2 and 2a+2b=4. What is b?'])test(q,null)
test("Meg finished ahead of Rex. Eli came in after Rex. Give me the finishing order, winner first.","Meg, Rex, Eli")
test("Rob, May and Jo sit in a row. Jo sits next to May. Rob is not in the last seat. May is in the second seat. List them from left to right.","Rob, May, Jo")
test("Ari finished before Eli. Lou finished before Eli. Give the order.",null)
test("Ali came in before Bob. Bob came in before Ali. Give the order.",null)
test("No one was slower than Fay. Jo finished after Emi. Give the order.","Emi, Jo, Fay")
test("def h(x):\n    if x == 0: return 2\n    if x == 1: return 4\n    return 3*h(x-1)-h(x-2)\nEvaluate h(4)",'68')
test("x = [1, 2]\ny = x\ny.append(5)\nx[0]=3\nprint(y)",'[3, 2, 5]')
test('x = [1, 2]\ny=x[:]\ny.append(5)\nx[0]=3\nprint(y)','[1, 2, 5]')
test("A cyclist moves 4 blocks north, 6 west and 2 south. What is the Manhattan distance from the origin?",'The net distances along the two axes are 6 and 2. On the grid that’s **8 blocks**.')
test("A cyclist moves 4 blocks north, 6 west and 2 south. How far is it in a straight line?",null)
test("Today is Friday. The game is 16 days away. What day is the game?",'16 days leaves a remainder of 2 after full weeks. The day is **Sunday**.')
test("Today is Friday. The game is 16 business days away. What day is the game?",null)
console.log(total,'independent checks passed')
