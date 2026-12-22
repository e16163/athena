const assert=require('node:assert/strict')
const plan=require('../Tutor.js')
let checks=0
for(const start of [0,1,11,12,13,17,22,23])for(const m of [0,5,30,59])for(const add of [1,16,45,60,99,181,720,1420,1441]){
 const mer=start<12?'am':'pm',pad=n=>String(n).padStart(2,'0')
 const q='If a meeting starts at '+(start%12||12)+':'+pad(m)+' '+mer+' and lasts '+add+' minutes, when does it end?'
 const d=new Date(Date.UTC(2020,0,1,start,m+add))
 const expected=(d.getUTCHours()%12||12)+':'+pad(d.getUTCMinutes())+' '+(d.getUTCHours()<12?'am':'pm')
 assert(plan(q,[]).current.includes(expected),q);checks++
}
for (const q of ['At 1:30 pm and 2:20 pm, 43 minutes apart?', 'I arrived at 8:00 am after 5 minutes. When did I leave?', 'My bus leaves at 9:00 am and takes 1 hour 45 minutes.','Translate 3:30 pm and 50 minutes.','I start at 12:21 am and finish 2.5 minutes later.']) {
 assert(!plan(q,[]).current.includes('Clock calculation'),q);checks++
}
console.log(checks,'clock checks passed')
