// Pure local tools. Neither student input nor generated text is evaluated as code.
// Retrieve one short, relevant user message within this chat. Avoid feeding
// old generated claims back as authoritative material.
function earlierContext(question, history, large) {
    if(history.length<=8) return "";
    const skip=new Set("about again before could earlier explain first have just last more please remember said show that their them then they this those what when where which with would your".split(" "));
    const words=s=>new Set((s.toLowerCase().match(/[\p{L}\p{N}]{4,}/gu)||[]).filter(w=>!skip.has(w)));
    const terms=words(question);
    const recall=/\b(earlier|remember|previously|before|originally|told you|my first)\b/i.test(question) || (large && /\b(?:my|mine|i|our)\b/i.test(question));
    if(!terms.size && !recall) return "";
    let best="",score=0;
    const older=history.slice(-40,-8);
    for(let i=older.length-2;i>=0;i-=2) {
        const found=words(older[i]);
        let count=0;
        for(const w of terms) if(found.has(w)) count++;
        if(count>score){score=count;best=older[i]}
    }
    if(/\bmy first (message|question|request)\b/i.test(question) && history.length<=40) best=history[0];
    else if(score<(recall?1:2)) return "";
    return best ? "Earlier user message, context only: "+JSON.stringify(best.slice(0,320))+"\n":"";
}
// Use exact integer arithmetic for an unambiguous forward duration.
// The model still handles phrasing and interpretation of the problem.
function clockEvidence(q) {
    const starts=Array.from(q.matchAll(/\b(1[0-2]|0?[1-9]):([0-5]\d)\s*([ap])\.?m\b/g));
    const spans=Array.from(q.matchAll(/(?:^|[^.\d,\-])(\d{1,4})\s*(?:min|mins|minutes?)\b/g));
    if(starts.length!==1||spans.length!==1||!(/\b(starts?|leaves?|left at|lasts?|takes?|took|runs?|trip|arrive|ends?|later|from|add|travel)\b/.test(q))) return "";
    if(/\b(ago|before|earlier|subtract|hours?|hrs?|seconds?|days?|timezone|zone|until|delay|translate|departed|arrived|minus|backwards?|difference|left(?! at))\b/.test(q))return "";
    const [,h,m,mer]=starts[0],length=Number(spans[0][1]);
    const t=(Number(h)%12+(mer==="p"?12:0))*60+Number(m)+length;
    const result=(Math.floor(t/60)%12||12)+":"+String(t%60).padStart(2,"0")+(t%1440<720?" am":" pm");
    return "Clock calculation (forward, same zone): "+starts[0][0]+" + "+length+" min = "+result+" (day +"+Math.floor(t/1440)+").\n";
}

// Optional exact computation for requests that ask just for a result.
// Return null on ambiguity. Never execute code supplied by the user.
function exactComputation(input) {
    if(input.length>480 || /\b(?:explain|show|why|proof|steps|reasoning|estimate|approximate|round to|translate|rewrite|example|describe|hint)\b/i.test(input))return null;
    const q=input.trim().toLowerCase().replace(/[−–]/g,"-").replace(/×/g,"*").replace(/÷/g,"/");
    const core=q.replace(/\b(?:give|return|output) only the (number|digits|answer|result)\b/g,"$1 only").replace(/^what value of ([a-z]) makes (.+) equals? /,"solve for $1: $2 = ").replace(/\s+one number[.!]?$/,"").replace(/(?:[.?;!]|,)?\s*(?:(?:just|only|return|give|output|answer with)\s+)?(?:(?:the|a)\s+)?(?:digits?|number|answer|result|value|integer)(?: only)?[.!]?$/,"").replace(/[.?!]$/,"").trim();
    const result=(kind,n)=>Number.isSafeInteger(n)?{kind,text:String(n)}:null;

    // Reversible text transforms require an explicit string or a single token.
    const original=input.trim().replace(/[.?!]?\s+(?:digits?|result|answer|output|value) only[.!]?$/i,"").replace(/[.?!]$/,"");
    const digits=original.match(/^(?:extract|keep|return|give)(?: just| only)?(?: the)? digits (?:in|from|of) ["']?([\w.-]+)["']?$/i);
    if(digits&&/\d/.test(digits[1]))return {kind:"Text",text:digits[1].replace(/\D/g,"")};
    const cas=original.match(/^(?:(?:convert|change) ["']?([a-z]+)["']? to (lowercase|uppercase)|(uppercase|lowercase)(?: the word)? ["']?([a-z]+)["']?)$/i);
    if(cas){
        const s=cas[1]||cas[4];
        return {kind:"Text",text:(cas[2]||cas[3]).toLowerCase()==="lowercase"?s.toLowerCase():s.toUpperCase()};
    }
    const word=original.match(/^(?:give|return|extract)(?: only)? the (first|last|second|third) word (?:in|of|from) (["'])([^"']+)\2(?:\. one word)?$/i);
    if(word){
        const items=word[3].trim().split(/\s+/);
        const text=items[{first:0,last:items.length-1,second:1,third:2}[word[1].toLowerCase()]];
        if(text)return {kind:"Text",text};
    }
    const expression=q.replace(/[.?!]? (?:reply with just the result|result only|answer only|number only|output only)[.!]?$/,"");
    const py=expression.match(/^python:? (.+)$/);
    if(py){
        // Only literal integer operations. Never execute input as source code.
        const op=py[1].match(/^(-?(?:0|[1-9]\d{0,12}))\s*(<<|>>|\*\*)\s*(\d{1,2})(?:\s*([+-])\s*(\d{1,12}))?$/);
        if(op && +op[3]<=52 && (!op[4] || op[2]==="**") && !(op[1].startsWith("-")&&op[2]==="**")){
            const a=BigInt(op[1]), b=BigInt(op[3]);
            const n=op[2]==="<<"?a<<b:op[2]===">>"?a>>b:a**b;
            return result("Integer arithmetic",Number(n+BigInt(op[5]||0)*(op[4]==="-"?-1n:1n)));
        }
    }
    const groups=core.match(/^(\d+) [a-z]+ each (?:have|hold|contain|carry) (\d+) ([a-z]+)[.?] (?:total|how many) \3(?: in (?:total|all))?$/);
    if(groups&&[groups[1],groups[2]].every(x=>Number.isSafeInteger(+x)))return result("Multiplication",+groups[1]*+groups[2]);
    const div=(py ? py[1]+" in python":core).match(/^(?:(?:evaluate|what is|compute|calculate)(?: the value of)? |python: )?(-?\d+)\s*(\/\/|%)\s*(-?\d+) in python$/);
    if(div && +div[3] && [+div[1],+div[3]].every(Number.isSafeInteger)){
        const a=BigInt(div[1]),b=BigInt(div[3]),floor=a/b-((a%b!==0n && (a<0n)!==(b<0n))?1n:0n);
        return result("Integer arithmetic",Number(div[2]==="//"?floor:a-b*floor));
    }
    const days=["sunday","monday","tuesday","wednesday","thursday","friday","saturday"];
    const short=q.replace(/\s*(?:one word|name only|answer only|one number)[.!]?$/,"").replace(/[.?!]$/,"");
    const anchored=short.match(/^if (yesterday|today|tomorrow) (?:was|is|will be) ([a-z]+), (?:what|which) day (?:was|is|will be) (yesterday|today|tomorrow)$/);
    const delta=short.match(/^(\d{1,7}|one|two|three|four|five|six|seven) days? (before|after) ([a-z]+) is (?:what|which) day$/);
    if(anchored||delta){
        const origin=days.indexOf(anchored?anchored[2]:delta[3]);
        const points=["yesterday","today","tomorrow"];
        const count=delta && (/^\d/.test(delta[1])?Number(delta[1]):"zero one two three four five six seven".split(" ").indexOf(delta[1]));
        const offset=anchored?points.indexOf(anchored[3])-points.indexOf(anchored[1]):count*(delta[2]==="before"?-1:1);
        const day=days[(origin+offset%7+7)%7];
        if(origin>=0)return {kind:"Calendar",text:day[0].toUpperCase()+day.slice(1)};
    }
    const relative=short.match(/^(?:today|it) is ([a-z]+)[.,] (?:what|which) day (?:is|will be|was) (yesterday|tomorrow|the day before yesterday|the day after tomorrow)$/);
    if(relative && days.includes(relative[1])){
        const shift=(relative[2].startsWith("the day")?2:1)*(relative[2].endsWith("yesterday")?-1:1);
        const day=days[(days.indexOf(relative[1])+shift+7)%7];
        return {kind:"Calendar",text:day[0].toUpperCase()+day.slice(1)};
    }
    const date=short.match(/^(?:today|it) is ([a-z]+)[.,] (?:what|which) (?:day|weekday)(?: is it| will it be| is)? (?:in |after )?(\d{1,7}) (days?|weeks?)(?: (ago|later|from now))?$/);
    if(date && days.includes(date[1])){
        const offset=Number(date[2])*(date[3][0]==="w"?7:1)*(date[4]==="ago"?-1:1);
        const day=days[(days.indexOf(date[1])+offset%7+7)%7];
        return {kind:"Calendar",text:day[0].toUpperCase()+day.slice(1)};
    }
    const turns=short.match(/^(?:(?:i am |i'm )?(?:look(?:ing)?|fac(?:e|ing))) (north|east|south|west)[.,]? (?:and |then )?(?:i )?(?:turn|pivot) (?:(90|180|270|360) degrees (?:to (?:my |the )?)?)?(left|right)(?: once)?(?: by (90|180|270|360) degrees)?[.,] (?:which way (?:do i face|are you facing)|(?:which |what )?direction(?: now| do i face| are you facing)?)$/);
    if(turns && !(turns[2]&&turns[4])){
        const compass=["north","east","south","west"];
        const move=Number(turns[2]||turns[4]||90)/90*(turns[3]==="left"?-1:1);
        return {kind:"Rotation",text:compass[(compass.indexOf(turns[1])+move+4)%4]};
    }

    // Parse a one-variable equation as a pair (coefficient, constant).
    // Only accept integer operations with exact solutions.
    if(core.includes("=")){
        const m=core.match(/^(?:(?:please )?(?:find|solve|calculate|what is)(?: for)?(?: ([a-z])(?: when| if| in)?)?\s*:?\s*)?([0-9a-z+*()=./\s-]+)$/);
        if(!m || m[2].length>150 || /\d\s+\d/.test(m[2]))return null;
        const vars=new Set(m[2].match(/[a-z]/g)||[]);
        if(vars.size!==1 || (m[1]&&!vars.has(m[1])))return null;
        const raw=m[2].replace(/\s/g,"").replace(/(\d|\))(?=[a-z(])/g,"$1*");
        const t=raw.match(/\d+|[a-z()+*=/-]/g);
        if(!t||t.join("")!==raw)return null;
        let i=0;
        function pair(a,b){if(!Number.isSafeInteger(a)||!Number.isSafeInteger(b))throw Error();return [a,b]}
        function atom(){
            const v=t[i++];
            if(v==="-"){const [a,b]=atom();return pair(-a,-b)}
            if(v==="("){const r=sum();if(t[i++]!==")")throw Error();return r}
            if(vars.has(v))return [1,0];
            if(!v||!/^\d+$/.test(v))throw Error();
            return pair(0,Number(v));
        }
        function product(){
            let [a,b]=atom();
            while(t[i]==="*"||t[i]==="/"){
                const op=t[i++], [c,d]=atom();
                if(op==="*"){
                    if(a&&c)throw Error();
                    [a,b]=pair(a*d+b*c,b*d);
                }else{
                    if(c||!d)throw Error();
                    [a,b]=pair(a/d,b/d);
                }
            }
            return [a,b]
        }
        function sum(){
            let [a,b]=product();
            while(t[i]==="+"||t[i]==="-"){
                const sign=t[i++]==="+"?1:-1, [c,d]=product();
                [a,b]=pair(a+sign*c,b+sign*d);
            }
            return [a,b]
        }
        try{
            const [a,b]=sum();
            if(t[i++]!=="=")return null;
            const [c,d]=sum(), [coef,total]=pair(a-c,d-b);
            if(i!==t.length||!coef)return null;
            const x=total/coef;
            if(!Number.isSafeInteger(x)||!Number.isSafeInteger(coef*x)||coef*x!==total)return null;
            return result("Algebra",x)
        }catch{return null}
    }
    const list=q.match(/^(?:please )?(?:sort|order|arrange)\s+(?:these numbers:?\s*)?(-?\d+(?:\s*,\s*-?\d+)+)(?:\s+(?:in )?(ascending|increasing|descending|decreasing)(?: order)?)?[.!]?\s*((?:(?:commas? without spaces|comma-separated(?: digits)?(?: with no spaces)?|no other text|no spaces|nothing else)[.!]?\s*)*)$/);
    if(list){
        const a=list[1].split(",").map(Number);
        if(!a.every(Number.isSafeInteger))return null;
        a.sort((x,y)=>x-y);
        if(["descending","decreasing"].includes(list[2]))a.reverse();
        return {kind:"Numeric sort",text:a.join(/(?:without|no) spaces/.test(list[3])?",":", ")}
    }

    // Apply signed changes to an initial integer, reversing the sign for ordinal ranks.
    const ord=core.match(/^(?:i (?:was|am|started) (?:ranked|in (?:position|place))|(?:my )?(?:rank|position)(?: was| is)?)\s*#?(\d+)[.,; ]+(.+?)(?:[.?,; ]+(?:what(?:'s| is) (?:my |the )?)?(?:new |current |final )?(?:rank|position|place)(?: now)?)?$/);
    const flow=core.replace(/[.?]\s*(?:how many|how much)(?: (?:do i have|are|is))? (?:remain|remains|left|now)$/,"");
    const stock=flow.match(/^(?:(?:how many|how much) ([a-z]+) (?:remain|are left|do i have left) if )?(?:i )?(?:start(?:ed)? with|have|had|begin with) (\d+)(?: ((?!and\b|then\b)[a-z]+))?[.,; ]+(.+?)$/);
    if(!ord&&!stock)return null;
    if(stock && stock[1] && stock[3] && stock[1]!==stock[3])return null;
    const initial=ord?ord[1]:stock[2],changes=ord?ord[2]:stock[4];
    let n=Number(initial);
    const words="zero one two three four five six seven eight nine ten eleven twelve".split(" ");
    const ops=ord ? {dropped:1,drop:1,fell:1,lost:1,rose:-1,gained:-1,climbed:-1,advanced:-1} :
        {spend:-1,spent:-1,lose:-1,lost:-1,remove:-1,removed:-1,subtract:-1,donate:-1,donated:-1,give:-1,gave:-1,discard:-1,discarded:-1,receive:1,received:1,add:1,added:1,gain:1,gained:1,get:1,bought:1,buy:1,earn:1,earned:1};
    if(!Number.isSafeInteger(n)||(ord&&n<1)||!/[a-z]/.test(changes))return null;
    for(const part of changes.split(/\s*(?:,|;|\band\b|\bthen\b)\s*/).filter(Boolean)){
        const m=part.match(/^(?:i )?([a-z]+) (\d+|[a-z]+)(?: (places?|positions?|spots?|ranks?))?$/);
        if(!m||!Object.prototype.hasOwnProperty.call(ops,m[1])||(!ord&&m[3]))return null;
        const x=/^\d+$/.test(m[2])?Number(m[2]):words.indexOf(m[2]);
        if(x<0||!Number.isSafeInteger(x))return null;
        n+=ops[m[1]]*x;
        if(!Number.isSafeInteger(n)||(ord&&n<1))return null;
    }
    return result(ord?"Rank calculation":"Calculator",n)
}

// Exact answers for everyday phrasing of things small language models get wrong:
// arithmetic, letter counts, weekdays and turns. Returns null unless the whole question fits.
const DAYS=["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"];
function calculate(text) {
    const t=text.match(/\d+(?:\.\d+)?|\.\d+|[-+*\/^()]/g)||[];
    if(!t.length || t.length>60 || t.join("")!==text.replace(/\s/g,"")) return null;
    let i=0;
    const atom=()=>{
        const v=t[i++];
        if(v==="(") {const r=sum();return t[i++]===")" ? r : NaN}
        return v===undefined || /^[-+*\/^()]$/.test(v) ? NaN : Number(v);
    };
    // -3^2 is -9 and powers group from the right.
    const power=()=>{const a=atom();if(t[i]==="^"){i++;return a**unary()}return a};
    const unary=()=>{if(t[i]==="-"){i++;return -unary()}return power()};
    const product=()=>{let a=unary();while(t[i]==="*"||t[i]==="/")a=t[i++]==="*" ? a*unary() : a/unary();return a};
    const sum=()=>{let a=product();while(t[i]==="+"||t[i]==="-")a=t[i++]==="+" ? a+product() : a-product();return a};
    const n=sum();
    // Past 2^53 the digits would be wrong, so leave those to the model's own wording.
    return i===t.length && Number.isFinite(n) && Math.abs(n)<=Number.MAX_SAFE_INTEGER ? n : null;
}
const gcd=(a,b)=>b ? gcd(b,a%b) : Math.abs(a);
function ratio(a,b) {
    const g=gcd(a,b)*(b<0?-1:1);
    return b/g===1 ? String(a/g) : a/g+"/"+b/g;
}
// {v:"x", c:[constant, x, x^2, ...]} for a one-letter polynomial with whole coefficients, else null.
// 5(x-4) becomes 5x-20. Anything with brackets it cannot open goes to the model.
function openBrackets(text) {
    return text.replace(/\s/g,"").replace(/([+-]?)(\d*)\*?\(([^()]+)\)(?![\^(a-z\d*])/g,(whole,sign,n,inside,at,all)=>{
        const p=/[a-z)*]$/.test(all.slice(0,at)) && !sign ? null : polynomial(inside);
        if(!p) return whole;
        const k=(sign==="-"?-1:1)*(n===""?1:n);
        return p.c.map((c,i)=>c*k ? (c*k<0?"-":"+")+Math.abs(c*k)+(i ? p.v+(i>1?"^"+i:"") : "") : "").join("")||"+0";
    });
}
function polynomial(text) {
    if(text.includes("(")) {const open=openBrackets(text);if(open.includes("(")) return null;text=open.replace(/^\+/,"")}
    const s=text.replace(/\s/g,"").replace(/²/g,"^2").replace(/³/g,"^3");
    if(!/^[+-]?(?:\d{1,6}\*?)?(?:[a-z](?:\^\d)?)?(?:[+-](?:\d{1,6}\*?)?(?:[a-z](?:\^\d)?)?)*$/.test(s) || /[+*-]$|[+-]{2}|\*[+-]|^$/.test(s)) return null;
    const c=Array(10).fill(0);
    let v="";
    for(const t of s.match(/[+-]?[^+-]+/g)) {
        const [,sign,n,letter,power]=t.match(/^([+-]?)(\d*)\*?([a-z]?)(?:\^(\d))?$/)||[];
        if(sign===undefined || (letter && v && letter!==v)) return null;
        if(letter) v=letter;
        c[letter ? Number(power ?? 1) : 0]+=(sign==="-"?-1:1)*Number(n===""?1:n);
    }
    return {v,c};
}
// Whole-question matches only. Anything with an extra condition goes to the model.
const UNITS={mm:["l",.001],cm:["l",.01],m:["l",1],km:["l",1000],inch:["l",.0254],ft:["l",.3048],yd:["l",.9144],mile:["l",1609.344],g:["w",1],kg:["w",1000],oz:["w",28.349523125],lb:["w",453.59237],ml:["v",1],l:["v",1000],gallon:["v",3785.411784],second:["t",1],minute:["t",60],hour:["t",3600],day:["t",86400],week:["t",604800]};
function unit(s) {
    const names={millimeter:"mm",centimeter:"cm",meter:"m",metre:"m",kilometer:"km",kilometre:"km",kms:"km",in:"inch",inches:"inch",foot:"ft",feet:"ft",yard:"yd",mi:"mile",gram:"g",kilogram:"kg",kilo:"kg",kgs:"kg",ounce:"oz",pound:"lb",lbs:"lb",milliliter:"ml",liter:"l",litre:"l",sec:"second",min:"minute",hr:"hour"};
    const one=s.replace(/s$/,"");
    return [s,one,names[s],names[one]].find(x=>x&&Object.hasOwn(UNITS,x));
}
const SLOPES={"sin(x)":"cos(x)","cos(x)":"-sin(x)","tan(x)":"sec^2(x)","ln(x)":"1/x","e^x":"e^x","1/x":"-1/x^2","sqrt(x)":"1/(2 sqrt(x))"};
const AREAS={"sin(x)":"-cos(x)","cos(x)":"sin(x)","e^x":"e^x","1/x":"ln|x|","ln(x)":"x ln(x) - x"};
// Whole-question matches only. Anything with extra conditions goes to the model.
function numberTool(q) {
    const s=q.replace(/^(?:(?:hey|ok|so|please|quick question)[:,]? )*/,"").replace(/^(?:in python,? )?(?:(?:what's|whats|what is|find|calculate|compute|tell me|how much is) )?(?:the )?/,"").replace(/ in python$/,"");
    const say=(kind,short,text)=>({kind,short:String(short),text:text||"**"+short+"**"});
    const show=n=>n.toLocaleString("en-US",{maximumFractionDigits:Math.abs(n)<1?4:2});
    const gcd=(a,b)=>b?gcd(b,a%b):a;
    let m=s.match(/^(\d{1,12})(?: % ?|%(?=\d)| mod(?:ulo)? )(\d{1,12})$/)||s.match(/^remainder (?:when|if|of) (\d{1,12}) (?:is )?divided by (\d{1,12})$/);
    if(m&&+m[2]) return say("Calculator",m[1]%m[2]);
    m=s.match(/^(least common multiple|lowest common multiple|lcm|greatest common (?:factor|divisor)|highest common factor|gcd|gcf|hcf) of (\d{1,6}) and (\d{1,6})$/);
    if(m&&+m[2]&&+m[3]) {const g=gcd(+m[2],+m[3]);return say("Calculator",show(/^l/.test(m[1])?m[2]*m[3]/g:g));}
    m=s.match(/^(\d{1,4})\/(\d{1,4}) of (\d{1,9})$/);
    if(m&&+m[2]) return say("Calculator",ratio(m[1]*m[3],+m[2]));
    m=s.match(/^(?:square root|sqrt) of (\d{1,12})$/);
    if(m) {const n=Math.sqrt(m[1]);return Number.isInteger(n)?say("Calculator",show(n)):say("Calculator",n.toFixed(4),"About **"+n.toFixed(4)+"**");}
    m=s.match(/^(\d{1,2}) factorial$|^factorial of (\d{1,2})$/);
    if(m&&(m[1]||m[2])<=18) {let n=1;for(let k=2;k<=(m[1]||m[2]);k++) n*=k;return say("Calculator",show(n));}
    m=s.match(/^is (\d{1,9}) (?:a )?prime(?: number)?$/);
    if(m) {
        const n=+m[1];let d=2;while(d*d<=n&&n%d) d++;
        return n<2?say("Calculator","No","**No.** Primes start at 2."):d*d>n?say("Calculator","Yes","**Yes**, "+n+" is prime."):say("Calculator","No","**No.** "+n+" = "+d+" × "+n/d+".");
    }
    m=s.match(/^(?:which is |which one is )?(bigger|larger|greater|smaller)[:,]? (\d+(?:\.\d+)?|\d+\/\d+) or (\d+(?:\.\d+)?|\d+\/\d+)$/);
    if(m) {
        const [a,b]=[m[2],m[3]].map(x=>x.split("/").map(Number)),d=a[0]*(b[1]??1)-b[0]*(a[1]??1);
        if(a[1]===0||b[1]===0) return null;
        return Math.abs(d)<1e-9?say("Calculator","equal","They are **equal**."):say("Calculator",(d>0)===(m[1]!=="smaller")?m[2]:m[3]);
    }
    m=s.match(/^(?:average|mean) of ((?:\d+(?:\.\d+)?(?:, and |,? and |, ?| )?){2,30})$/);
    if(m) {const v=m[1].match(/\d+(?:\.\d+)?/g).map(Number);return v.length>1?say("Calculator",show(v.reduce((a,b)=>a+b)/v.length)):null;}
    m=s.match(/^(?:convert )?(-?\d+(?:\.\d+)?) ?(?:degrees? |°)?(f|c|fahrenheit|celsius) (?:to|in|into) (?:degrees? |°)?(f|c|fahrenheit|celsius)$/);
    if(m&&m[2][0]!==m[3][0]) return say("Unit conversion",show(m[2][0]==="f"?(m[1]-32)/1.8:m[1]*1.8+32)+"°"+m[3][0].toUpperCase());
    m=s.match(/^(?:convert )?(\d+(?:\.\d+)?) ?([a-z]+) (?:to|in|into) ([a-z]+)$/);
    const h=!m&&s.match(/^how many ([a-z]+) (?:are |is )?(?:there )?(?:are )?in (an?|\d+(?:\.\d+)?) ([a-z]+)$/);
    if(h) m=[0,/^a/.test(h[2])?1:h[2],h[3],h[1]];
    if(m) {
        const a=unit(m[2]),b=unit(m[3]);
        if(a&&b&&a!==b&&UNITS[a][0]===UNITS[b][0]) return say("Unit conversion",show(m[1]*UNITS[a][1]/UNITS[b][1])+" "+m[3]);
    }
    const go=q.match(/(\d+(?:\.\d+)?) ?(mph|km\/h|kph)\b/),time=q.match(/(\d+(?:\.\d+)?) hours?\b/);
    if(go&&time&&(q.match(/\d+(?:\.\d+)?/g)||[]).length===2&&/\b(?:how far|how many (?:miles|km|kilometers))\b/.test(q)&&!/\b(?:then|stop\w*|rest\w*|back|return|each|both|half|quarter|left|remain\w*|more|less|than|apart|another|away|minutes?|late|early|speeds?|slows?|break|every|gallons?|wind|current)\b/.test(q))
        return say("Calculator",show(go[1]*time[1])+(go[2]==="mph"?" miles":" km"));
    m=s.match(/^(?:integrate|(?:integral|antiderivative) of) (.+?)(?: dx| with respect to x)?$/);
    if(m) {
        const p=polynomial(m[1]);
        if(AREAS[m[1]]) return say("Calculus",AREAS[m[1]]+" + C");
        if(!p||(p.v&&p.v!=="x")||p.c.some(n=>!Number.isInteger(n))) return null;
        let out="";
        for(let k=9;k>=0;k--) if(p.c[k]) {const f=ratio(Math.abs(p.c[k]),k+1);out+=(p.c[k]<0?(out?" - ":"-"):(out?" + ":""))+(f==="1"?"":f.includes("/")?"("+f+")":f)+"x"+(k?"^"+(k+1):"");}
        return out?say("Calculus",out+" + C"):null;
    }
    return null;
}
function mathTool(q) {
    const number=numberTool(q);
    if(number) return number;
    const slope=q.match(/^(?:(?:what's|whats|what is|find|calculate|compute|give me) )?(?:the )?derivative of (?:f\(x\) ?= ?|y ?= ?)?(.+?)(?: with respect to [a-z])?$/)||q.match(/^differentiate (.+)$/);
    if(slope) {
        if(SLOPES[slope[1]]) return {kind:"Algebra",short:SLOPES[slope[1]],text:"**"+SLOPES[slope[1]]+"**"};
        const p=polynomial(slope[1]);
        if(!p || !p.v) return null;
        let out="";
        for(let k=9;k>0;k--) {
            const n=p.c[k]*k;
            if(n) out+=(n<0 ? (out?" - ":"-") : (out?" + ":""))+(Math.abs(n)===1&&k>1 ? "" : Math.abs(n))+(k>1 ? p.v+(k>2?"^"+(k-1):"") : "");
        }
        return {kind:"Algebra",short:out||"0",text:"**"+(out||"0")+"**"};
    }
    q=q.replace(/[ ,]+(?:plz|pls|please|thanks|thx)$/,"");
    const equation=q.match(/^(?:solve|find [a-z] (?:if|when|in|for)|what is [a-z] (?:if|when)|what's [a-z] (?:if|when))(?: for [a-z])?(?: the equation)?:? ([^=]+)=([^=]+?)(?: for ([a-z]))?$/)||
        q.match(/^([^=]+)=([^=]+?)[,.;?]? (?:what is|what's|whats|solve for|find) ([a-z])$/);
    if(equation) {
        const a=polynomial(equation[1]),b=polynomial(equation[2]);
        const v=a&&b&&(a.v||b.v);
        if(!v || (a.v&&b.v&&a.v!==b.v) || (equation[3]&&equation[3]!==v)) return null;
        const c=a.c.map((n,k)=>n-b.c[k]);
        if(c.slice(3).some(Boolean)) return null;
        let roots;
        if(c[2]) {
            const d=c[1]*c[1]-4*c[2]*c[0],r=Math.round(Math.sqrt(d));
            if(d<0 || r*r!==d) return null;
            roots=[[-c[1]-r,2*c[2]],[-c[1]+r,2*c[2]]].sort((x,y)=>x[0]/x[1]-y[0]/y[1]).map(x=>ratio(...x));
        } else if(c[1]) roots=[ratio(-c[0],c[1])];
        else return null;
        roots=[...new Set(roots)];
        return {kind:"Algebra",short:roots.join(", "),text:roots.map(r=>"**"+v+" = "+r+"**").join(" or ")};
    }
    if(/\b(?:chance|probability)\b/.test(q) && /\b(?:two|2|a pair of) (?:(?:fair|standard|normal|six-sided|6-sided|regular) )*dice\b/.test(q) && /\b(?:total|totals|totaling|sum|sums|add up to|adding up to|added together)\b/.test(q) &&
       !/\b(?:least|most|more|less|over|under|not|or|and|than|even|odd|prime|doubles?|between|exceeds?|given|if|different|first|each|twice|times)\b/.test(q.replace(/^if (?:i|you|we) roll/,"").replace(/^(?:i|you) roll/,""))) {
        const n=q.replace(/\b(?:2|two|a pair of) (?:(?:fair|standard|normal|six-sided|6-sided|regular) )*dice\b/g,"").match(/\d+/g)||[];
        if(n.length===1 && n[0]>=2 && n[0]<=12) {
            const ways=6-Math.abs(7-n[0]),short=ratio(ways,36);
            return {kind:"Probability",short,text:"**"+short+"**, about "+(100*ways/36).toFixed(1)+"%. "+ways+" of the 36 rolls "+(ways===1?"adds":"add")+" up to "+n[0]+"."};
        }
    }
    const money=q.match(/\$\d[\d,]*(?:\.\d{1,2})?(?![\d%])/g)||[],percent=q.match(/\b\d{1,2}(?:\.\d)?(?:%| percent\b)/g)||[];
    if(money.length===1 && percent.length===1 && (q.match(/\d[\d,.]*/g)||[]).length===2) {
        const price=Number(money[0].replace(/[$,]/g,"")),part=Math.round(price*parseFloat(percent[0])+1e-9)/100;
        const show=n=>"$"+n.toLocaleString("en-US",{minimumFractionDigits:Number.isInteger(n)?0:2,maximumFractionDigits:2});
        if(/\boff\b/.test(q) && /(?:how much (?:is it|do i pay|will i pay|would i pay|does it cost|is it now)|(?:sale|final|new) price|what (?:do|will|would) i pay)(?: now)?$/.test(q) &&
           !/\b(?:save[ds]?|savings|tax|tip|coupon|then|extra|another|additional|original(?:ly)?|before|after|was|each|per|off (?:by|of)|two|three|both)\b/.test(q)) {
            const n=Math.round((price-part)*100)/100;
            return {kind:"Calculator",short:show(n),text:"**"+show(n)+"** ("+show(price)+" - "+show(part)+")"};
        }
        if(/\btip\b/.test(q) && /(?:\btotal(?: with (?:the )?tip)?|\bin (?:all|total)|\bwith (?:the )?tip)$/.test(q) && !/\b(?:split|each|people|friends|including|tax|already|includes?|without|off|coupon|discount|save|give|change)\b/.test(q)) {
            const n=Math.round((price+part)*100)/100;
            return {kind:"Calculator",short:show(n),text:"**"+show(n)+"** ("+show(price)+" + "+show(part)+")"};
        }
        if(/(?:what's|whats|what is|how much is|calculate) (?:an?|the) \d{1,2}(?:\.\d)?(?:%| percent) tip(?: (?:on|for) (?:an? |the )?\$[\d,.]+(?: (?:bill|dinner|lunch|meal|check|tab))?)?$/.test(q) && !/\b(?:total|with|split|each|people|including|tax|already|includes?)\b/.test(q))
            return {kind:"Calculator",short:show(part),text:"**"+show(part)+"**"};
    }
    return null;
}
const OPPOSITES=[["tall","short"],["heavy","light"],["old","young"],["fast","slow"],["big","small"],["large","small"],["strong","weak"],["rich","poor"],["high","low"],["long","short"]];
// "A is taller than B. B is taller than C. Who is shortest?" Answers only when the facts force it.
function orderTool(q) {
    const parts=q.replace(/^if /,"").split(/[.;?]\s*|,? (?:and|but) (?=[a-z]+ is )|, (?=who|which)/).map(s=>s.trim()).filter(Boolean);
    if(parts.length<3 || parts.length>6) return null;
    const base=w=>{const s=w.replace(/(?:er|est)$/,"");return s.endsWith("i") ? s.slice(0,-1)+"y" : s.replace(/([gt])\1$/,"$1").replace(/^larg$/,"large")};
    const ask=parts.pop().match(/^(?:who|which one)(?: is|'s|s)? (?:the )?([a-z]+est|in the middle)(?: (?:one|person|of (?:them|all|the three)))?$/);
    if(!ask) return null;
    let pair=null;
    const above=new Map(),names=new Set();
    for(const s of parts) {
        const m=s.match(/^([a-z]+) is ([a-z]+er) than ([a-z]+)$/);
        if(!m || m[1]===m[3] || /^(?:he|she|it|they|this|that)$/.test(m[1]+"") || /^(?:he|she|it|him|her|them|this|that|me|you)$/.test(m[3])) return null;
        const w=base(m[2]),p=pair ? (pair.includes(w)?pair:null) : OPPOSITES.find(x=>x.includes(w));
        if(!p) return null;
        pair=p;
        const [hi,lo]=w===p[0] ? [m[1],m[3]] : [m[3],m[1]];
        names.add(hi);names.add(lo);
        above.set(hi,[...(above.get(hi)||[]),lo]);
    }
    // A forced order visits everyone in one chain.
    const order=[],left=new Set(names);
    while(left.size) {
        const top=[...left].filter(x=>![...left].some(y=>(above.get(y)||[]).includes(x)));
        if(top.length!==1) return null;
        order.push(top[0]);left.delete(top[0]);
    }
    let pick;
    if(ask[1]==="in the middle") {if(order.length!==3) return null;pick=order[1]}
    else {const w=base(ask[1]);if(!pair.includes(w)) return null;pick=w===pair[0] ? order[0] : order.at(-1)}
    const cap=s=>s[0].toUpperCase()+s.slice(1);
    const most=w=>w==="big" ? "biggest" : w==="large" ? "largest" : w.replace(/y$/,"i")+"est";
    return {kind:"Order",short:cap(pick),text:"**"+cap(pick)+"**. In order from "+most(pair[0])+" to "+most(pair[1])+": "+order.map(cap).join(", ")+"."};
}
// Start time plus a duration. Same forward-only limits as clockEvidence.
function clockTool(q) {
    const s=q.replace(/,? (?:in the )?same time ?zone/,"");
    const times=[...s.matchAll(/\b(1[0-2]|0?[1-9])(?::([0-5]\d))? ?([ap])\.?m\b\.?|\b(1[0-2]|0?[1-9]):([0-5]\d)\b/g)];
    const spans=[...s.matchAll(/\b(?:(\d{1,2}) ?(?:hours?|hrs?)(?:,? (?:and )?(\d{1,2}) ?(?:min|mins|minutes?))?|(\d{1,3})[ -]?(?:min|mins|minutes?))\b/g)];
    if(times.length!==1 || spans.length!==1) return null;
    if((s.replace(times[0][0],"").replace(spans[0][0],"").match(/\d/))) return null;
    if(!/\b(?:when|what time) (?:do|does|did|will|is|would|am|should) .*\b(?:arrive|get there|get home|be there|ends?|finish|done|ready|land|over)$/.test(s)) return null;
    if(/\b(?:ago|before|earlier|until|delay(?:ed)?|late|early|break|stops?|stopped|twice|each|every|per|if|zone|ahead|behind|half|already|left(?! at)|remaining|but|except|total|both)\b/.test(s) || /\b(?:ends?|ended|finish(?:es|ed)?|arrives?|arrived|lands?|landed|over|done|by|until) (?:at |by )?\d/.test(s)) return null;
    const t=times[0],x=spans[0],mer=t[3]||"";
    const start=(Number(t[1]||t[4])%12+(mer==="p"?12:0))*60+Number(t[2]||t[5]||0);
    const end=start+(x[3] ? Number(x[3]) : Number(x[1])*60+Number(x[2]||0));
    const short=(Math.floor(end/60)%12||12)+":"+String(end%60).padStart(2,"0")+(mer ? (end%1440<720?" am":" pm") : "");
    return {kind:"Clock",short,text:"**"+short+"**"+(mer&&end>=1440 ? " the next day" : "")+"."};
}
// Spelling questions about one word. A language model reads word pieces, not letters, so code is exact here.
function spellTool(input) {
    const q=input.trim().toLowerCase().replace(/[’‘]/g,"'").replace(/["“”*]/g,"").replace(/\s+/g," ").replace(/[?.! ]+$/,"")
        .replace(/^(?:(?:hey|hi|ok|so|please|athena|quick question|can you help|(?:can|could) you(?: please)?|tell me)[,:?]? )+/,"").replace(/ (?:for me|please)$/,"");
    const W="([a-z]{2,24})", the="(?:(?:the|this) word:? )?";
    const back="(?:backwards?|in reverse(?: order)?|reversed)";
    const flip=q.match(new RegExp("^(?:spell|write|say|type) "+the+W+" "+back+"$"))
        || q.match(new RegExp("^(?:what(?:'s| is)|whats) "+the+W+" (?:spelled |written )?"+back+"$"))
        || q.match(new RegExp("^how (?:do|would) (?:you|i) (?:spell|write|say) "+the+W+" "+back+"$"))
        || q.match(new RegExp("^(?:reverse|flip)(?: the letters (?:in|of))? (?:the|this) word(?: for me)?:? "+W+"$"))
        || q.match(new RegExp("^(?:reverse|flip) the letters (?:in|of) "+W+"$"))
        || q.match(new RegExp("^(?:what(?:'s| is) |give me )?the reverse of the word "+W+"$"));
    if(flip && !/^(?:it|this|that|them|something|text|words?|list|string|array|number)$/.test(flip[1])) {
        const out=[...flip[1]].reverse().join("");
        return {kind:"Spelling",short:out,text:"\""+flip[1]+"\" backwards is **"+out+"**."};
    }
    const names={first:1,second:2,third:3,fourth:4,fifth:5,sixth:6,seventh:7,eighth:8,ninth:9,tenth:10};
    const O="(first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|last|\\d{1,2}(?:st|nd|rd|th))";
    const at=q.match(new RegExp("^(?:what(?:'s| is)|whats|give me)? ?the "+O+" letter (?:in|of) "+the+W+"$"))
        || q.match(new RegExp("^(?:which|what) letter (?:is|comes) "+O+" in "+the+W+"$"));
    if(at) {
        const n=at[1]==="last" ? at[2].length : names[at[1]] || parseInt(at[1]);
        if(n<1 || n>at[2].length) return null;
        return {kind:"Spelling",short:at[2][n-1],text:"The "+at[1]+" letter of \""+at[2]+"\" is **"+at[2][n-1]+"**."};
    }
    const size=q.match(new RegExp("^how many letters (?:are |are there )?(?:in|does) "+the+W+"(?: have)?$"));
    if(size && !/^(?:english|alphabet|total|all|spanish|french|greek|hawaiian)$/.test(size[1]))
        return {kind:"Spelling",short:String(size[1].length),text:"\""+size[1]+"\" has **"+size[1].length+"** letters."};
    return null;
}
// Evaluate a small, bounded integer language for tracing examples. No eval,
// property access, imports, arbitrary calls or execution of user source.
function traceIntegers(input) {
    if(input.length>1200 || /\b(?:break|yield|lambda|exec|import|input|eval|raise|try|finally|exit)\b/.test(input) || !/\b(?:print|def)\b/.test(input) || /\b(?:explain|why|fix|write|debug|error|modify|instead|change|javascript)\b/i.test(input))return null;
    const fail=()=>{throw Error("unsupported trace")};
    const check=x=>Number.isSafeInteger(x)?x:fail();
    let budget=10000;
    function tick(){if(--budget<0)fail()}
    const operations={'+':(a,b)=>a+b,'-':(a,b)=>a-b,'*':(a,b)=>a*b,'%':(a,b)=>a-Math.floor(a/b)*b,'//':(a,b)=>Math.floor(a/b)};
    const priority={'+':1,'-':1,'*':2,'%':2,'//':2};
    function value(src,vars,call,depth=0){
        if(depth>32 || src.length>210)fail();
        const t=src.match(/[A-Za-z_]\w*|\d+|\/\/|\S/g)||[];
        let pos=0;
        function expr(min,level){
            tick();if(level>24)fail();
            const x=t[pos++];let v;
            if(x==='('){v=expr(1,level+1);if(t[pos++]!==')')fail()}
            else if(x==='-')v=-expr(3,level+1);
            else if(/^(0|[1-9]\d*)$/.test(x))v=check(+x);
            else if(call && t[pos]==='('){pos++;const n=expr(1,level+1);if(t[pos++]!==')')fail();v=call(x,n,depth+1)}
            else if(vars.has(x))v=vars.get(x);
            else fail();
            check(v);
            while(Object.hasOwn(priority,t[pos])&&priority[t[pos]]>=min){
                const op=t[pos++],b=expr(priority[op]+1,level+1);
                v=check(operations[op](v,b));
            }
            return v;
        }
        const result=expr(1,0);
        if(pos!==t.length)fail();
        return result;
    }
    function condition(src,vars){
        const m=src.match(/^(.+?)\s*(==|!=|>=|<=|<|>)\s*(.+)$/);
        if(!m)fail();
        const a=value(m[1],vars),b=value(m[3],vars);
        return {'==':a===b,'!=':a!==b,'>=':a>=b,'<=':a<=b,'<':a<b,'>':a>b}[m[2]];
    }
    const format=x=>Array.isArray(x)?'['+x.join(', ')+']':String(x);
    const answer=x=>({kind:'Code trace',short:format(x),text:format(x)});
    try {
        const src=input.trim().replace(/\r/g,'').replace(/^\x60{3}(?:python|py)?\n/,'').replace(/\n\x60{3}$/,'');
        const fn=src.match(/^def (\w+)\((\w+)\):\s*([\s\S]+?)[.\n]\s*(?:what is|evaluate|calculate) (\w+)\((\d+)\)[?.]?$/i);
        if(fn){
            if(fn[1]!==fn[4])fail();
            const cases=[],memo=new Map();
            const lines=fn[3].trim().split(/\n\s*/);
            const last=lines.pop().match(/^return (.+)$/);
            if(!last)fail();
            let body=last[1];
            for(const line of lines){
                const m=line.trim().match(/^if (.+):\s*return (.+)$/);
                if(!m)fail();
                cases.push([m[1],m[2]]);
            }
            const ternary=body.match(/^(.+) if (.+) else (.+)$/);
            if(ternary){cases.push([ternary[2],ternary[1]]);body=ternary[3]}
            function call(name,n,depth){
                tick();if(name!==fn[1] || depth>32)fail();
                if(memo.has(n))return memo.get(n);
                const vars=new Map([[fn[2],n]]);
                const rule=cases.find(([test])=>condition(test,vars));
                const result=value(rule?rule[1]:body,vars,call,depth);
                memo.set(n,result);return result;
            }
            return answer(call(fn[1],+fn[5],0));
        }
        let code=src.replace(/^(?:what (?:is printed|does (?:this |the )?(?:python |code |program )?print|is the output)|[^\n?]{1,80}\b(?:output|print)\b[^\n?]{0,50})\?\s*/i,'');
        const inline=code.match(/^([^;]+);\s*(for \w+ in [^:]+:)\s*([^;]+);\s*(print\(.+\))$/);
        if(inline)code=[inline[1],inline[2],'    '+inline[3],inline[4]].join('\n');
        const lines=code.split('\n').filter(x=>x.trim());
        if(lines.length>40||lines.some(l=>/\t/.test(l)))fail();
        const vars=new Map();
        const output=lines.pop().match(/^print\(([A-Za-z_]\w*)\)$/);
        if(!output)fail();
        const indent=i=>lines[i].length-lines[i].trimStart().length;
        function list(s){
            const a=s.match(/^\[(.*)\]$/);
            if(a)return a[1].trim()?a[1].split(',').map(t=>value(t,vars)):[];
            const range=s.match(/^range\((.+)\)$/);
            if(!range)fail();
            const g=range[1].split(',').map(x=>value(x,vars));
            let [start,end,step=1]=g.length===1?[0,g[0]]:g;
            if(!step||g.length>3)fail();
            const out=[];
            for(let i=start;step>0?i<end:i>end;i+=step){tick();out.push(i)}
            return out;
        }
        function run(i,end,depth){
            if(depth>8)fail();
            const pad=indent(i);
            while(i<end){
                tick();if(indent(i)!==pad)fail();
                const line=lines[i++].trim();
                let m=line.match(/^for (\w+) in (.+):$/);
                const cond=line.match(/^if (.+):$/);
                if(m||cond){
                    const start=i;
                    while(i<end&&indent(i)>pad)i++;
                    if(start===i)fail();
                    if(m){
                        for(const v of list(m[2])){vars.set(m[1],v);run(start,i,depth+1)}
                    }else{
                        const yes=condition(cond[1],vars);
                        if(yes&&run(start,i,depth+1))return true;
                        if(i<end&&indent(i)===pad&&lines[i].trim()==='else:'){
                            const other=++i;
                            while(i<end&&indent(i)>pad)i++;
                            if(i===other)fail();
                            if(!yes&&run(other,i,depth+1))return true;
                        }
                    }
                }else if(line==='continue')return true;
                else if((m=line.match(/^(\w+)\.append\((.+)\)$/))){
                    const a=vars.get(m[1]);if(!Array.isArray(a))fail();a.push(value(m[2],vars));
                }else if((m=line.match(/^(\w+)\[(\d+)\]\s*=\s*(.+)$/))){
                    const a=vars.get(m[1]);if(!Array.isArray(a)||+m[2]>=a.length)fail();a[+m[2]]=value(m[3],vars);
                }else if((m=line.match(/^([A-Za-z_]\w*)\s*([+*%-]?)=\s*(.+)$/))){
                    const [,name,op,rhs]=m;
                    if(!op&&rhs.startsWith('['))vars.set(name,list(rhs));
                    else if(!op&&Array.isArray(vars.get(rhs)))vars.set(name,vars.get(rhs));
                    else if(!op&&rhs.endsWith('[:]'))vars.set(name,vars.get(rhs.slice(0,-3)).slice());
                    else{
                        const v=value(rhs,vars);
                        vars.set(name,op?check(operations[op](check(vars.get(name)),v)):v);
                    }
                }else fail();
            }
        }
        if(!lines.length||indent(0)!==0||run(0,lines.length,0)||!vars.has(output[1]))fail();
        return answer(vars.get(output[1]));
    }catch{return null}
}

// Closed schemas for deterministic tasks. Anything with extra instructions,
// incompatible units, or ambiguous wording falls through to the language model.
// Net grid distance only when the user specifies a rectilinear metric.
// Never turn an ambiguous route, driving distance or straight line into L1.
function gridDistance(q){
    if(!/\b(?:grid|manhattan distance|along streets|city blocks)\b/.test(q))return null;
    const m=q.match(/^(?:(?:a |the )?[a-z]+ (?:goes|went|travels|walks|moves|runs|walk|walked|drove|drive|drives)|move|walk|go) (.+?)[.?] (.+)$/);
    if(!m||!/^(?:sticking to the grid, |on (?:a|the) grid, )?(?:how many (?:city )?blocks (?:is (?:it|she|he)|am i|are we|are they) from (?:where (?:it|she|he|i|we|they) (?:began|started)|the start|the origin)|what is (?:the |my )?manhattan distance (?:back|from (?:the start|the origin)))$/.test(m[2]))return null;
    const legs=m[1].split(/,? and (?:then )?|, (?:then )?| then /);
    if(legs.length<2||legs.length>12)return null;
    let x=0,y=0;
    for(const leg of legs){
        const part=leg.match(/^(\d{1,6}) (?:blocks? |streets? |avenues? )?(?:back |over )?(?:to the )?(north|south|east|west|uptown|downtown|right|left)$/);
        if(!part)return null;
        const n=Number(part[1]),dir=part[2];
        if(/left|right/.test(dir)&&!/(uptown|downtown)/.test(q))return null;
        if(/east|right/.test(dir))x+=n;
        else if(/west|left/.test(dir))x-=n;
        else if(/north|uptown/.test(dir))y+=n;
        else y-=n;
    }
    const total=Math.abs(x)+Math.abs(y);
    return {kind:'Grid distance',short:String(total),text:'The net distances along the two axes are '+Math.abs(x)+' and '+Math.abs(y)+'. On the grid that’s **'+total+' blocks**.'};
}
function weekdayOffset(q){
    if(!/\b(?:weekday|day of the week|what day|which day)\b/.test(q))return null;
    const days=q.match(/\b(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b/g);
    const offsets=q.match(/\b\d{1,6} days? (?:away|from now|ago|later|earlier)\b/g);
    if(days?.length!==1||offsets?.length!==1||(q.match(/\d+/g)||[]).length!==1)return null;
    if(!/\b(?:today|this morning|this evening|it) (?:is|was) (?:a )?(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b/.test(q))return null;
    if(!/\b(?:away|from now|ago)\b/.test(offsets[0])||/\b(?:not|except|including|yesterday|tomorrow|weekends?|skip|if|then|wasn't)\b/.test(q))return null;
    if(!/(?:which weekday|what weekday|what day|what day of the week) (?:is|will|was|does) (?:the |my )?[a-z ]+$/.test(q))return null;
    const n=parseInt(offsets[0],10),d=DAYS.findIndex(s=>s.toLowerCase()===days[0]);
    const answer=DAYS[(d+7+(offsets[0].endsWith('ago')?-1:1)*(n%7))%7];
    return {kind:'Calendar',short:answer,text:n+' days leaves a remainder of '+n%7+' after full weeks. The day is **'+answer+'**.'};
}

function checkedCalculation(input){
    if(input.length>1200)return null;
    if(/\b(?:def|print)\b/.test(input))return traceIntegers(input);
    if(input.length>450||/\b(?:why|explain|steps|prove|approximate|estimate|exclude|excluding|business|working days|holiday|except|ignore|include today)\b/i.test(input))return null;
    const q=input.toLowerCase().trim().replace(/\s+/g,' ').replace(/[?!.]+$/,'');
    const direct=gridDistance(q)||weekdayOffset(q)||solveOrdering(q)||categorical(q)||simultaneous(q)||filterSum(q);
    if(direct)return direct;
    const result=(kind,x,text)=>({kind,short:String(x),text:text||String(x)});
    const months='january february march april may june july august september october november december'.split(' ');
    const weekdays='Sunday Monday Tuesday Wednesday Thursday Friday Saturday'.split(' ');
    let m=q.match(/^(?:(?:what|which) (?:date|day|day of the week)(?: is| will it be| falls)? |calculate |find the date )?(\d{1,5}) (days?|weeks?) (after|before|from) ([a-z]+) (\d{1,2}),? (\d{4})$/);
    if(m){
        const mon=months.indexOf(m[4]),day=+m[5],year=+m[6];
        if(mon<0||year<1000||day<1)return null;
        const d=new Date(Date.UTC(year,mon,day));
        if(d.getUTCMonth()!==mon)return null;
        d.setUTCDate(day+(m[3]==='before'?-1:1)*Number(m[1])*(m[2][0]==='w'?7:1));
        const month=months[d.getUTCMonth()],date=month[0].toUpperCase()+month.slice(1)+' '+d.getUTCDate()+', '+d.getUTCFullYear();
        const wd=weekdays[d.getUTCDay()];
        return result('Calendar',q.includes('day of the week')?wd:date,wd+', '+date);
    }
    m=q.match(/^(?:convert |write |express )?(\d{1,12}) (?:in|as|to) (binary|hexadecimal|hex|octal|base (?:[2-9]|[12]\d|3[0-6]))$/);
    if(m)return result('Number base',Number(m[1]).toString(({binary:2,hexadecimal:16,hex:16,octal:8})[m[2]]||+m[2].slice(5)).toUpperCase());
    m=q.match(/^(?:what is the remainder when |compute |calculate |what is )?(\d{1,6})\s*(?:\^|\*\*)\s*(\d{1,4}) (?:is divided by|modulo|mod|%) (\d{1,6})$/);
    if(m && +m[3]>0){
        let r=1%(+m[3]);for(let i=0;i<+m[2];i++)r=(r*Number(m[1]))%Number(m[3]);
        return result('Remainder',r);
    }
    m=q.match(/^(?:[a-z ]{1,40} )?(?:went|changed|rose|grew|increased|dropped|fell) from (\$?)(\d{1,8}(?:\.\d{1,2})?) to \1(\d{1,8}(?:\.\d{1,2})?)(?: (?:a|per) (?:day|month|year|week))?[.,] (?:by (?:what|which) percent(?:age)? did (?:it|they) (?:go up|go down|increase|decrease|change)|what(?:'s| is) the (?:percent|percentage) (?:change|increase|decrease))$/);
    if(m&&+m[2]>0){
        const a=+m[2],b=+m[3],pct=Number((100*Math.abs(b-a)/a).toFixed(6));
        if((b<a&&/go up|increase$/.test(q))||(b>a&&/go down|decrease$/.test(q)))return null;
        return result('Percent change',pct+'%', 'Relative to '+a+', that is '+(a===b?'no change':b>a?'an increase':'a decrease')+' of **'+pct+'%**.');
    }
    const fraction=(x,y,unit,why)=>{
        if(!Number.isSafeInteger(x)||!Number.isSafeInteger(y)||x<0||y<=0)return null;
        let a=x,b=y;while(b){const r=a%b;a=b;b=r}
        const f=y===a?String(x/a):x/a+'/'+y/a;
        return result('Rate calculation',f,why+' **'+f+' '+unit+'**'+(y===a?'.':' (about '+Number((x/y).toFixed(3))+' '+unit+').'));
    };
    m=q.match(/^how many (liters|litres|ml|gallons) of (\d{1,3})% ([a-z]+) (?:must|should|need to) be added to (\d{1,5}) \1 of (\d{1,3})% \3 to (?:make|obtain|get|produce) (?:a |an )?(\d{1,3})% (?:mixture|solution|blend)$/);
    if(m){
        let [,unit,strong,,volume,weak,target]=m;
        if(Math.max(+weak,+strong,+target)>100||!+volume||(+target-weak)*(strong-target)<=0)return null;
        return fraction(volume*Math.abs(target-weak),Math.abs(strong-target),unit,'Balance the dissolved amount. The added volume is '+volume+' × '+Math.abs(target-weak)+' / '+Math.abs(strong-target)+' =');
    }
    if(/\b(?:tank|pool|reservoir)\b/.test(q)&&/^(?:one|a|the first) (?:pipe|pump|hose) fills/.test(q)){
        const req=q.match(/^(.+?)[.?!] (?:with all (?:three |of them )?open, )?how (?:many hours|long) (?:to fill the (?:empty )?(?:tank|pool|reservoir)|will it take to fill (?:it|the (?:tank|pool|reservoir)))(?: together)?$/);
        if(req){
            const pieces=req[1].split(/(?:\. | and |, )/);
            if(pieces.length<2||pieces.length>5)return null;
            let n=0,d=1,terms=[];
            for(const line of pieces){
                const t=line.match(/^(?:(?:one|a|the first|the second|another) (?:pipe|pump|hose|drain)|another)(?: (fills|empties|drains)(?: (?:a |an |the )?(?:empty |full )?(?:tank|pool|reservoir|it))?)? in (\d{1,3}) hours?$/);
                if(!t||!+t[2]||(!t[1]&&(!line.startsWith('another in')||!terms.length||terms.at(-1).startsWith('−'))))return null;
                const sign=t[1]&&t[1]!=='fills'?-1:1;
                n=n*t[2]+sign*d;d*=t[2];terms.push((sign<0?'− ':terms.length?'+ ':'')+'1/'+t[2]);
            }
            return fraction(d,n,'hours','The net rate is '+terms.join(' ')+' tanks per hour. Taking its reciprocal gives');
        }
    }
    return null;
}

// A categorical proposition constrains possible memberships of a single
// individual. Existential witnesses may be distinct. Test entailment by
// checking satisfiability with the negation of the proposed conclusion.
function categorical(q){
    const clauses=q.split(/[.;]\s+/);
    if(clauses.length<2||clauses.length>10)return null;
    let ask=clauses.pop(),possible=false;
    if(/^(?:can|could) any [a-z]+ be [a-z]+$/.test(ask)){
        possible=true;ask=ask.replace(/^(?:can|could) any /,'some ').replace(' be ',' are ');
    }else if(/^(?:does it follow that|can we conclude that|must it be true that) /.test(ask)){
        ask=ask.replace(/^(?:does it follow that|can we conclude that|must it be true that) /,'');
    }else return null;
    const names=new Map();
    function bit(word){
        if(!names.has(word))names.set(word,names.size);
        return 1<<names.get(word);
    }
    function parse(s){
        const m=s.match(/^(all|some|no) ([a-z]+) are (not )?([a-z]+)$/);
        if(!m||m[3]&&m[1]!=='some')return null;
        const a=bit(m[2]),b=bit(m[4]);
        const inside=m[1]==='no'||(m[1]==='some'&&!m[3]);
        return {exists:m[1]==='some',matches:x=>Boolean(x&a)&&Boolean(x&b)===inside};
    }
    const rules=clauses.map(parse),goal=parse(ask);
    if(!goal||rules.includes(null)||names.size>10)return null;
    function satisfiable(rules){
        const witnesses=rules.filter(p=>p.exists),bans=rules.filter(p=>!p.exists);
        return witnesses.every(p=>{
            for(let i=1;i<(1<<names.size);i++)if(p.matches(i)&&!bans.some(b=>b.matches(i)))return true;
            return false;
        });
    }
    if(!satisfiable(rules))return null;
    const yes=possible?satisfiable([...rules,goal]):!satisfiable([...rules,{...goal,exists:!goal.exists}]);
    const short=yes?'Yes':'No';
    return {kind:'Logic',short,text:short+'. '+(possible?(yes?'The stated conditions allow that overlap.':'The stated conditions rule out that overlap.'):(yes?'Negating the conclusion contradicts the premises.':'The premises can all hold while the conclusion is false.'))};
}

function simultaneous(q){
    if(!q.includes('=')||!/(?:solve for|what is|find) [a-z]\b/.test(q)||/\d\s+\d/.test(q))return null;
    const m=q.match(/^(?:solve(?: for [a-z] and [a-z])?[: ]+)?([a-z0-9* +\-=]+?)(?: and |,\s*|;\s*)([a-z0-9* +\-=]+?)(?:[.,]? (?:what is|find) ([a-z]))?$/);
    if(!m)return null;
    const vars=new Set();
    function linear(s){
        const row=new Map();
        const sides=s.split('=');
        if(sides.length!==2)return null;
        for(let i=0;i<2;i++){
            const raw=sides[i].replace(/ /g,''),terms=raw.match(/[+-]?[^+-]+/g);
            if(!terms||terms.join('')!==raw)return null;
            for(const term of terms){
                const v=term.match(/^([+-]?)(?:(\d{1,5})\*?([a-z])|([a-z])|(\d{1,5}))$/);
                if(!v)return null;
                const key=v[3]||v[4]||'';
                if(key)vars.add(key);
                row.set(key,(row.get(key)||0)+(i?-1:1)*(v[1]==='-'?-1:1)*Number(v[2]||v[5]||1));
            }
        }
        return row;
    }
    const a=linear(m[1]),b=linear(m[2]);
    if(!a||!b||vars.size!==2||(m[3]&&!vars.has(m[3])))return null;
    const [x,y]=vars;
    const det=(i,j)=>(a.get(i)||0)*(b.get(j)||0)-(a.get(j)||0)*(b.get(i)||0);
    const divisor=det(x,y);
    if(!divisor)return null;
    const xv=ratio(det(y,''),divisor),yv=ratio(det('',x),divisor);
    const text=x+' = '+xv+', '+y+' = '+yv;
    return {kind:'Linear system',short:m[3]?(m[3]===x?xv:yv):text,text};
}

function filterSum(q){
    if(!/\b(?:add|sum|total)\b/.test(q))return null;
    const nums=q.match(/(?:^|[: ]+)(-?\d{1,8}(?:,\s*-?\d{1,8})+(?:,? and -?\d{1,8})?)(?=[.?, ]|$)/);
    if(!nums)return null;
    const rest=q.replace(nums[1],'#');
    if(!/^(?:out of #,? which are multiples of \d+\? what do they add up to|(?:sum|add|total)(?: up)?(?: the)? (?:odd|even)(?: values| numbers| entries)?(?: here| in| from)?[: ]+#|(?:here are )?[a-z ]+: #\. (?:remove|discard|toss out|drop) (?:all|every|the) (?:odd|even)(?: numbers| values| one| ones)? and (?:tell me what the leftovers sum to|sum the rest|add the rest))$/.test(rest))return null;
    const mult=rest.match(/multiples of (\d+)/);
    const divisor=mult?Number(mult[1]):2;
    if(divisor<1||!Number.isSafeInteger(divisor))return null;
    const exclude=/\b(?:remove|discard|toss out|drop)\b/.test(rest);
    const divisible=Boolean(mult)||(/\beven\b/.test(rest)!==exclude);
    const chosen=nums[1].match(/-?\d+/g).map(Number).filter(n=>Boolean(divisible)===(n%divisor===0));
    const short=String(chosen.reduce((a,b)=>a+b,0));
    return {kind:'Filtered sum',short,text:chosen.length?chosen.join(' + ')+' = **'+short+'**':'No values match. The sum is 0.'};
}

// Find a unique permutation for a fully parsed small ordering problem.
// Ambiguous or contradictory constraints are left for the LLM to discuss.
function solveOrdering(q){
    if(!/\b(?:order|first|last|left to right)\b/.test(q))return null;
    const clauses=q.split(/[.;]\s+/),request=clauses.pop();
    const seat=/left to right/.test(request);
    if(!/^(?:(?:give me|list|give|what is|what's|tell me) (?:the )?(?:(?:finishing|finish|race|arrival|seating) order|order|them|everyone)(?:,? (?:winner first|first to last|from first to last|from left to right|left to right))?|who (?:finished|came in|was|placed) (?:first|last))$/.test(request))return null;
    const names=new Set(),checks=[];
    const roster=clauses[0]?.match(/^([a-z ,]+) (?:sit|are seated|stand) in a (?:row|line)(?: of ([a-z]+|\d+) (?:people|seats))?$/);
    const countWords='zero one two three four five six seven'.split(' ');
    if(roster){
        const rosterNames=roster[1].split(/,? and |, /);
        for(const name of rosterNames)names.add(name);
        if(!seat||names.size!==rosterNames.length||rosterNames.some(n=>!/^[a-z]+$/.test(n)))return null;
        if(roster[2]&&names.size!==Number(roster[2])&&names.size!==countWords.indexOf(roster[2]))return null;
        clauses.shift();
    }
    function add(name){
        if(roster&&!names.has(name))return false;
        if(/^(he|she|they|i|you|it|someone|anyone|nobody|everyone)$/.test(name))return false;
        names.add(name);return true;
    }
    for(const c of clauses){
        let m=c.match(/^(?:no one|nobody) (?:was|is|finished|came in) (slower|later|earlier|faster) than ([a-z]+)$/);
        if(m&&!seat){
            if(!add(m[2]))return null;
            checks.push(p=>p.get(m[2])===(/slower|later/.test(m[1])?names.size-1:0));continue;
        }
        if((m=c.match(/^([a-z]+) (?:is|sits|was|finished) (not )?(?:in )?(?:the )?(first|second|third|fourth|fifth|sixth|seventh|last)(?: seat| place| position)?$/))){
            if(!add(m[1]))return null;
            const ix='first second third fourth fifth sixth seventh last'.split(' ').indexOf(m[3]);
            checks.push(p=>{
                const target=ix===7?names.size-1:ix;
                return target<names.size && (p.get(m[1])===target)===!m[2];
            });
            continue;
        }
        if((m=c.match(/^([a-z]+) (?:is|sits|was) (not at either end|at (?:an|one) end)$/))){
            if(!add(m[1]))return null;
            checks.push(p=>{
                const i=p.get(m[1]),end=i===0||i===names.size-1;
                return m[2].startsWith('not')?!end:end;
            });continue;
        }
        m=c.match(/^([a-z]+) (?:is|was|arrived|finished|came in|crossed the line|sits|sat) (immediately |directly |right |somewhere )?(before|after|ahead of|behind|earlier than|later than|slower than|faster than|left of|right of|next to|not next to) ([a-z]+)$/);
        if(!m||!add(m[1])||!add(m[4])||m[1]===m[4])return null;
        if(!seat&&/left of|right of/.test(m[3]))return null;
        const adjacent=m[2]&&m[2]!=='somewhere ';
        checks.push(p=>{
            const delta=p.get(m[1])-p.get(m[4]);
            if(m[3].endsWith('next to'))return (Math.abs(delta)===1)===(m[3]==='next to');
            const before=/before|ahead of|earlier than|faster than|left of/.test(m[3]);
            return (!adjacent||Math.abs(delta)===1)&&before===(delta<0);
        });
    }
    if(names.size<2||names.size>7||!checks.length)return null;
    const solutions=[],pos=new Map();
    function visit(){
        if(solutions.length>1)return;
        if(pos.size===names.size){
            if(checks.every(ok=>ok(pos)))solutions.push([...pos.keys()]);
            return;
        }
        for(const n of names)if(!pos.has(n)){pos.set(n,pos.size);visit();pos.delete(n)}
    }
    visit();
    if(solutions.length!==1)return null;
    const line=solutions[0].map(s=>s[0].toUpperCase()+s.slice(1));
    const text=request.startsWith('who ')?line[request.endsWith('first')?0:line.length-1]:line.join(', ');
    return {kind:'Ordering',text,short:text};
}

function everydayTool(input) {
    const checked=checkedCalculation(input);
    if(checked)return checked;
    const spelled=spellTool(input);
    if(spelled) return spelled;
    // Remainders come before the guard below, which skips questions about code.
    const rest=input.trim().toLowerCase().replace(/[?.!= ]+$/,"");
    if(/(?:% ?\d+|\bmod(?:ulo)? \d+|^(?:in python,? )?what is \d+ ?% ?\d+)$/.test(rest.replace(/ in python$/,""))) {const n=numberTool(rest);if(n) return n;}
    if(input.length>160 || /\b(?:explain|show|why|how do|how to|steps?|prove|estimate|roughly|python|java|javascript|code|hex|binary|mod)\b/i.test(input)) return null;
    const q=input.trim().toLowerCase().replace(/[’‘]/g,"'").replace(/[−–]/g,"-").replace(/[“”]/g,'"').replace(/\s+/g," ")
        .replace(/[.,]? (?:(?:just|only) the (?:number|answer|result)|(?:number|digits?|answer|result|one word) only|one word)[.!]?$/,"").replace(/[?.!= ]+$/,"");

    if(/\b\d+-\d+-\d|\b\d{3}-\d{4}\b/.test(q)) return null;
    const exact=mathTool(q)||clockTool(q)||orderTool(q);
    if(exact) return exact;
    const ask=q.match(/^(?:hey |ok |so |please |can you |could you )*(?:what(?:'s|s| is| does)|calculate|compute|work out|how much is|tell me|solve)? ?(.+?)(?: equals?)?$/);
    const lead=/^(?:hey |ok |so |please |can you |could you )*(?:what|calc|comp|work|how much|tell|solve)/.test(q);
    if(ask) {
        const e=ask[1].replace(/(\d),(?=\d{3}\b)/g,"$1").replace(/\bthe\b /g,"")
            .replace(/(\d+(?:\.\d+)?) ?(?:%|percent) of /g,"$1/100*")
            .replace(/ (?:raised )?to (?:the )?power of /g,"^").replace(/ (?:raised )?to (?:the )?(\d+)(?:st|nd|rd|th)(?: power)?/g,"^$1")
            .replace(/ squared/g,"^2").replace(/ cubed/g,"^3")
            .replace(/ (?:times|multiplied by) |(?<=\d) ?[x×] ?(?=\d)/g,"*").replace(/ divided by |÷/g,"/").replace(/ plus /g,"+").replace(/ minus /g,"-");
        // A bare "9-11" or "555-1234" is not clearly a sum, so ask for a lead-in or a worded operator.
        if((lead || e!==ask[1] || /\d ?[+*] ?\d/.test(e)) && /\d ?[-+*\/^]+ ?[-(]?[\d.(]/.test(e) && !/\d \d/.test(e)) {
            const f=e.replace(/\s/g,"").match(/^(\d{1,4})\/(\d{1,4})([-+*])(\d{1,4})\/(\d{1,4})$/);
            if(f && +f[2] && +f[5]) {
                const [a,b,c,d]=[f[1],f[2],f[4],f[5]].map(Number);
                const short=f[3]==="*" ? ratio(a*c,b*d) : ratio(a*d+(f[3]==="+"?1:-1)*c*b,b*d);
                return {kind:"Calculator",short,text:"**"+short+"**"};
            }
            const n=calculate(e);
            // "9/11" and "24/7" are usually not sums, and 1/2 + 1/3 deserves a fraction.
            if(n!==null && !/^(?:\d+\/\d+|9-11)$/.test(ask[1]) && Number(n.toFixed(6))===Number(n.toPrecision(12))) {
                const short=Number.isInteger(n) ? n.toLocaleString("en-US") : String(Number(n.toPrecision(10)));
                return {kind:"Calculator",short:short.replace(/,/g,""),text:"**"+short+"**"};
            }
        }
    }

    const letters=q.match(/^(?:hey |so |ok )*how many (?:times does )?(?:the )?(?:letters? )?["']?([a-z])["']?(?:'?s)?(?: appears?| are| is| there)*(?: there)? in (?:the )?(?:word |name )?["']?([a-z]{2,40})["']?$/);
    if(letters) {
        const n=letters[2].split(letters[1]).length-1;
        return {kind:"Letter count",short:String(n),text:"There "+(n===1?"is":"are")+" **"+n+"** \""+letters[1]+"\""+(n===1?"":"s")+" in \""+letters[2]+"\"."};
    }

    const day=q.match(/^(?:if )?(?:today is|today's|it is|it's) ([a-z]+)[,.;]? (?:so |then )?(?:what|which) (?:day|weekday)(?: of the week)?(?: will it be| is it| was it| will it have been| is| was)?(?: it)? (?:in )?(\d{1,6}|an?|one|two|three|four|five|six|seven|eight|nine|ten) (days?|weeks?)(?: (from now|from today|later|ago))?$/);
    if(day) {
        const from=DAYS.findIndex(d=>d.toLowerCase()===day[1]);
        const words=["zero","one","two","three","four","five","six","seven","eight","nine","ten"];
        const count=/^\d/.test(day[2]) ? Number(day[2]) : /^an?$/.test(day[2]) ? 1 : words.indexOf(day[2]);
        if(from>=0) {
            const shift=count*(day[3][0]==="w"?7:1)*(day[4]==="ago"?-1:1);
            const short=DAYS[((from+shift)%7+7)%7];
            return {kind:"Calendar",short,text:"**"+short+"**."};
        }
    }

    const facing=q.match(/^(?:if )?(?:i'm|im|i am|you're|you are|i|she is|he is) (?:currently )?(?:fac(?:e|ing)|looking) (north|east|south|west)[,.]? (?:and |then |and then )?(?:i |you |she |he )?((?:(?:then |and |and then )?(?:i )?(?:turns? (?:left|right|around)|make a (?:left|right)(?: turn)?)[,.]? ?)+)(?:now )?(?:(?:which|what) (?:way|direction) (?:am i|are you|is she|is he|do i) ?(?:now )?(?:facing|looking|face)?(?: now)?|where am i facing(?: now)?)$/);
    if(facing) {
        const compass=["north","east","south","west"];
        const turn={left:3,right:1,around:2};
        const moves=facing[2].match(/left|right|around/g);
        const short=compass[moves.reduce((n,m)=>n+turn[m],compass.indexOf(facing[1]))%4];
        return {kind:"Directions",short,text:"You're facing **"+short+"**."};
    }
    return null;
}

// Reads "3/4", "1 1/2", "x = 7", "$30" or "15%" as a number, else NaN.
function plainNumber(text) {
    const m=text.toLowerCase().replace(/\*\*|[$%,]/g,"").trim().replace(/^[a-z] ?= ?/,"").replace(/[.!]$/,"").match(/^(-?)(?:(\d+) )?(\d+(?:\.\d+)?|\.\d+)(?: ?\/ ?(\d+))?$/);
    if(!m || (m[2] && !m[4])) return NaN;
    return (m[1]?-1:1)*(Number(m[2]||0)+Number(m[3])/Number(m[4]||1));
}
// When Athena asked a study question and this message answers it, returns instructions for marking it.
// "check" is the question to answer separately when no tool can work it out. The result comes back as "verdict".
function markAnswer(question, history, verdict) {
    const users=history.filter((_,i)=>i%2===0).join("\n");
    if(!/\b(?:quiz|test|teach|tutor) (?:me|us)\b|\bask me\b.*\bquestions?\b|\bpractice (?:questions?|problems?)\b|\bhelp me (?:learn|study|understand)\b/i.test(users)) return {hint:""};
    const parts=(history.at(-1)||"").split(/\n+|(?<=[.!?:])\s+/).map(t=>t.replace(/\*\*/g,"").trim()).filter(Boolean);
    let at=parts.findLastIndex(t=>t.endsWith("?"));
    if(at<0) at=parts.findLastIndex(t=>/^(?:solve|find|calculate|simplify|convert|name|add|subtract|multiply|divide)\b/i.test(t));
    // Only a question that ends the reply is waiting for an answer. Answer choices may follow it.
    if(at>=0 && parts.slice(at+1).some(t=>!/^(?:[-*•]\s*)?\(?[a-d1-4][).:]/i.test(t))) return {hint:""};
    const asked=parts[at];
    const q=question.trim();
    if(!asked || !q || q.length>200 || q.includes("?")) return {hint:""};
    if(/\b(?:don'?t|do not) (?:know|get|understand)\b|\b(?:no idea|not sure|idk|give up|confused|i'm lost|stuck|hint)\b/i.test(q))
        return {hint:"The user is stuck on "+JSON.stringify(asked.slice(0,200))+" Explain it more simply with one small example, then ask an easier question about the same idea.\n"};
    if(/^(?:stop|quit|exit|end|enough|no more|next|skip|another|more|continue|go on|thanks?|thank you|ok(?:ay)?|yes|yeah|sure|ready|no|hi|hello|hey|teach|explain|quiz|test|give|show|make|draw|write|tell|what|why|how|who|whos|whose|when|where|which|whats|wheres|is|are|was|were|do|does|did|has|have|can|could|should|would|please|let'?s|i want|i meant?|wait|bro|bruh|lol|nvm|never ?mind|change|forget|you|ur|you'?re|im|i'm|be|but|also|and|harder|easier)\b/i.test(q)) return {hint:""};
    // "3/4" or "-8" is an answer. "5*6" is still a calculation.
    if(/^[\d\s.()+*×÷^\/-]+$/.test(q) && Number.isNaN(plainNumber(q))) return {hint:""};
    const tool=everydayTool(asked.replace(/^(?:question \d+|q\d+)[:.)] */i,""));
    const right=tool ? plainNumber(tool.short) : NaN, given=plainNumber(q);
    // 0.33 is a fair answer for 1/3.
    const places=(q.match(/\.(\d+)/)||["",""])[1].length, slack=places>1 ? 0.5*10**-places+1e-9 : 1e-9;
    const checked=!Number.isNaN(right) && !Number.isNaN(given);
    const answer=checked ? tool.short : verdict?.answer, correct=checked ? Math.abs(right-given)<=slack : verdict?.correct;
    return {check:checked ? "" : parts.slice(at).join("\n").slice(0,600),
        hint:"You asked: "+JSON.stringify(asked.slice(0,200))+" The user's answer is in the last line. "+
        (answer ? "Checked: the right answer is "+answer+", so the user is "+(correct?"correct":"wrong")+". Tell them so kindly, with a short reason. "
            : "First state the right answer with a short reason, then say whether the user's answer matches it. ")+
        "Finish with one new question on the same subject.\n"};
}
const CHART=/\b(bar|line|pie) ?(?:chart|graph|plot)\b/;
// Draws what the message fully describes. Anything less exact goes to the model with the same tags.
function romanTool(q,history) {
    if(!/\b(?:in|as|to|into) roman numerals?\b|\broman numerals? (?:for|of)\b/i.test(q)) return null;
    const n=Number((q.match(/\b\d{1,4}\b/)||(q.length<40 && (history.at(-1)||"").match(/\b\d{1,4}\b/))||[])[0]);
    if(!n || n>3999) return null;
    let left=n,out="";
    for(const [v,t] of [[1000,"M"],[900,"CM"],[500,"D"],[400,"CD"],[100,"C"],[90,"XC"],[50,"L"],[40,"XL"],[10,"X"],[9,"IX"],[5,"V"],[4,"IV"],[1,"I"]]) while(left>=v) {out+=t;left-=v}
    return {kind:"Numbers",short:out,text:"**"+out+"** is "+n+" in Roman numerals."};
}
function drawingTool(input,history=[]) {
    input=input.trim().replace(/^(?:hey|ok|okay|hi),? /i,"").replace(/^(?:darw|drwa|draww|drow)\b/i,"draw").replace(/[ ,]+(?:plz|pls|please|thx|thanks)[.!?]*$/i,"");
    const ordered=input.match(/^(?:(?:can|could) you )?(?:make|turn|put|show) (?:it|that|this|them|those)(?: (?:into|in|as))? an? ((?:bar|line|pie) ?(?:chart|graph))[.!?]*$/i),data=ordered && history.filter((_,i)=>i%2===0).reverse().find(t=>(t.match(/\d/g)||[]).length>1);
    // "Make it a bar chart" uses the numbers from the message before.
    if(data) input="draw a "+ordered[1]+" of "+data.replace(/^[^:\d]*: */,"");
    else if(/^(?:an? )?(?:bar|line|pie) ?(?:chart|graph|plot)\b/i.test(input)) input="draw "+input;
    const q=input.trim().toLowerCase().replace(/−/g,"-").replace(/²/g,"^2").replace(/³/g,"^3").replace(/[.!?]+$/,"");
    const n=String.raw`(\d{1,5}(?:\.\d{1,3})?)(?: ?(?:cm|mm|m|km|in|inch|inches|ft|feet|units?))?`;
    const ask=q.match(/^(?:please |can you |could you )?(?:draw|sketch|show|make|graph|plot|create)(?: me)? (?:an? |the )?(.+)$/);
    if(!ask) return null;
    const what=ask[1].replace(/^(?:simple |basic )?(?:diagram|picture|drawing|sketch) of (?:an? |the )?/,"");
    // No sizes given: draw an ordinary one and say so.
    const plain={parallelogram:["parallelogram:6,4","A **parallelogram** has two pairs of parallel sides, and its opposite sides and angles are equal. This one has base 6 and height 4, so its area is 6 × 4 = 24."],
        rectangle:["rectangle:6,4","A **rectangle** has four right angles. This one is 6 by 4, so its area is 24."],square:["rectangle:4,4","A **square** has four equal sides and four right angles. This one has sides of 4, so its area is 16."],
        circle:["circle:5","A **circle** with radius 5. Its area is 25π, about 78.5."],triangle:["triangle:3,4,5","A **triangle** with sides 3, 4 and 5. It is a right triangle, because 3² + 4² = 5²."]}[what];
    if(plain) return {kind:"Drawing",text:"[["+plain[0]+"]]\n"+plain[1]};
    const slanted=what.match(new RegExp("^parallelogram (?:with |of )?(?:an? )?base(?: of)? "+n+"(?:,| and|, and) (?:an? )?height(?: of)? "+n+"$"));
    if(slanted && +slanted[1] && +slanted[2]) return {kind:"Drawing",text:"[[parallelogram:"+slanted[1]+","+slanted[2]+"]]\nA parallelogram with base "+slanted[1]+" and height "+slanted[2]+"."};
    let m=what.match(new RegExp("^(?:right |scalene |isosceles |equilateral )?triangle with (?:sides?|side lengths)(?: of)?(?: length)? "+n+"(?:,| and|, and|) "+n+"(?:,| and|, and|) "+n+"$"));
    if(m) {
        const [a,b,c]=m.slice(1).map(Number).sort((x,y)=>x-y);
        if(a<=0 || a+b<=c) return {kind:"Drawing",text:"No triangle has sides "+a+", "+b+" and "+c+". The two shorter sides must add up to more than the longest one."};
        const square=Math.abs(a*a+b*b-c*c)<1e-6;
        return {kind:"Drawing",text:"[[triangle:"+a+","+b+","+c+"]]\n"+(square ? "This is a **right triangle**, because "+a+"² + "+b+"² = "+c+"²." : "A triangle with sides "+a+", "+b+" and "+c+".")};
    }
    m=what.match(new RegExp("^circle (?:with |of )?(?:an? )?(radius|diameter)(?: of)? "+n+"$"));
    if(m && +m[2]) return {kind:"Drawing",text:"[[circle:"+(m[1]==="radius"?+m[2]:m[2]/2)+"]]\nA circle with "+m[1]+" "+m[2]+"."};
    m=what.match(new RegExp("^(?:rectangle )(?:that is |of |with sides )?"+n+" ?(?:by|x|×|and) ?"+n+"$"))||what.match(new RegExp("^square (?:with |of )?(?:sides?(?: length)?(?: of)? )?"+n+"$"));
    if(m && +m[1] && +(m[2]||1)) return {kind:"Drawing",text:"[[rectangle:"+m[1]+","+(m[2]||m[1])+"]]\nA "+(m[2]?"rectangle "+m[1]+" by "+m[2]:"square with sides of "+m[1])+"."};
    m=what.match(/^vector(?: of)? ?[(\[<]? ?(-?\d{1,6}(?:\.\d{1,3})?) ?, ?(-?\d{1,6}(?:\.\d{1,3})?) ?[)\]>]?$/);
    if(m && (+m[1] || +m[2])) {
        const size=Math.hypot(+m[1],+m[2]);
        return {kind:"Drawing",text:"[[vector:"+m[1]+","+m[2]+"]]\nThe vector ("+m[1]+", "+m[2]+") has length "+(Number.isInteger(size)?size:"about "+size.toFixed(2))+"."};
    }
    const chart=what.match(/^(bar|line|pie) ?(?:chart|graph|plot)(?: (?:of|for|with|showing))?(?: [a-z ,'’]+:)? ?(.+)$/);
    if(chart) {
        // Names keep the capitals the user typed.
        const items=input.trim().replace(/[.!?]+$/,"").slice(-chart[2].length).split(/ *(?:,(?! ?\d{3}\b)(?: and)?|;| and ) */).map(t=>t.match(/^(\d+(?:\.\d+)?)%? (?:for |of )?([\p{L}][\p{L}\p{N} '&-]{0,24})$/u)?.slice(1) || t.match(/^([\p{L}][\p{L}\p{N} '&-]{0,24}?)(?: ?[:=] ?| (?:is |at )?)(\d+(?:\.\d+)?)%?$/u)?.slice(1).reverse());
        if(items.length>1 && items.length<=12 && items.every(Boolean) && items.some(x=>+x[0]))
            return {kind:"Chart",text:"[["+chart[1]+":"+items.map(([v,k])=>k+"="+v).join("|")+"]]"};
        return null;
    }
    const f=what.match(/^(?:graph of |function |equation |line |curve |parabola )*(?:y|f\(x\)) ?= ?(.+)$/);
    if(f && f[1].length<=60) {
        if(curve(f[1])) return {kind:"Graph",text:"[[graph:"+f[1]+"]]\n**y = "+f[1].replace(/\*/g,"·")+"**, for x from −5 to 5."};
    }
    return null;
}
// Points "x,y|x,y" for a formula in x. An empty entry is a gap, such as the one in 1/x at zero.
function curve(formula) {
    const names=["sin","cos","tan","sqrt","abs","ln","exp","pi"];
    const s=formula.replace(/\s/g,"").replace(/\be\^/g,"exp^");
    const tokens=s.match(/sin|cos|tan|sqrt|abs|ln|exp|pi|x|\d+(?:\.\d+)?|[-+*\/^()]/g)||[];
    if(tokens.join("")!==s || !tokens.includes("x")) return null;
    let code="";
    tokens.forEach((t,i)=>{
        const before=tokens[i-1];
        if(before && /^(?:x|pi|\)|\d.*)$/.test(before) && /^(?:[a-z]+|\(|\d.*)$/.test(t)) code+="*";
        if(t==="-" && (!before || before==="(")) code+="0";
        if(t==="exp") code+="Math.E"; else code+=t==="^"?"**":t;
    });
    let at;
    // Safe: every token came from the fixed list above.
    try {at=new Function("x",...names,"return "+code)} catch {return null}
    const wild=/[\/]|tan/.test(code) ? 20 : 1e6;
    const out=[];
    for(let i=-50;i<=50;i+=wild===20?1:2) {
        const x=i/10,y=at(x,Math.sin,Math.cos,Math.tan,Math.sqrt,Math.abs,Math.log,Math.exp,Math.PI);
        if(typeof y==="number" && Number.isFinite(y) && Math.abs(y)<=wild) out.push(x+","+Number(y.toFixed(3)));
        else if(out.length && out.at(-1)) out.push("");
    }
    return out.filter(Boolean).length>4 ? out.join("|") : null;
}

// Answer choices, written-out math, or a long problem with several numbers in it.
function hardProblem(text){
    if((text.match(/(?:^|\n)\s*\(?[A-J][).:]\s*\S/g)||[]).length>2) return true;
    if(/\\[a-z]{2,}|\$[^$\n]*[=^_\\+*][^$\n]*\$/i.test(text)) return true;
    const numbers=(text.match(/\d+(?:[.,]\d+)*/g)||[]).length;
    if(text.length>60 && /\b(?:solve|compute|calculate|evaluate|determine|simplify|factor|integrate|differentiate|prove|derive|find (?:the|all|a|an|x|y|how))\b/i.test(text) && (numbers || /[=^+]/.test(text))) return true;
    // Counting, chance, whole-number and shape problems go wrong when rushed, however short they are.
    if(text.length>60 && (numbers || /\b(?:two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|each)\b/i.test(text)) && /\b(?:probability|how many (?:different |distinct |possible )?(?:ways|combinations|arrangements|outfits|integers|digits|factors|divisors|sides)|(?:positive|negative|consecutive|even|odd) integers?|perfect (?:square|cube)|(?:common|terminating) (?:fraction|decimal)|multiples? of|divisible by|remainder|arithmetic (?:mean|sequence)|geometric (?:mean|sequence)|perimeter|surface area, in|polygon|quadrilateral|hexagon|pentagon|(?:right|isosceles|equilateral) triangle|triangle (?:has|with|whose)|interior angle)\b/i.test(text)) return true;
    return text.length>90 && numbers>1 && /[.,;] |\bif\b/i.test(text) && /\b(?:how (?:many|much|long|far|fast|old)|what (?:is|are|was|will|would|fraction|percent)|find)\b/i.test(text);
}
function planTurn(question, history, large, verdict) {
    // Thousands of spaces in a row froze the patterns below for a second. Shorter runs stay, because code needs its indentation.
    const tidy = question.replace(/[^\S\n]{40,}/g, " ".repeat(40));
    const q = tidy.trim().toLowerCase().replace(/−/g, "-");
    const recent = history.slice(-6);
    const needsLesson = /\b(teach|learn|explain|understand|lesson|walk me through|what (?:is|are)|how (?:does|do|can)|confused|break down)\b/.test(q);
    let topic = "";
    if (/\blinear\s+(?:algebra|algerba|algbra|lagrbra|algerbra|alg)\b/.test(q)) topic="linear";
    if (!q.includes("c++") && /\bvectors?\b/.test(q) && !/\b(diseases?|virus|biology|graphics?|illustrator|mosquito(?:es)?|malaria|attack|security|cyber\w*|programming|cpp|embedding|clone|plasmid|genetic|space|eigen)\b/.test(q)) topic="vector";
    const steps=[
      String.raw`**Linear algebra starts with movement.** Imagine a map with east to the right and north pointing up. Walking three blocks east and two north gives a displacement called a **vector**.

$$\vec v=\begin{pmatrix}3\\2\end{pmatrix}$$
[[vector:3,2]]

The arrow describes the change in position. You can start somewhere else and take the same walk. A **matrix** can describe a rule that changes every arrow, like stretching every horizontal distance by two.

We'll build up from vectors to combinations, systems of equations and transformations.

**Try it** From (1, 4), where would that walk end? Add the horizontal and vertical changes separately.`,
      String.raw`**A vector describes a change.** A point says where you are. A displacement vector says how to move. For example, (3, 4) means go three units right and four up, regardless of where you start.
[[vector:3,4]]
The arrow is the diagonal of a right triangle. Its length follows from the Pythagorean theorem.
$$\|\vec v\|=\sqrt{3^2+4^2}=5$$

The entries are its components. In higher dimensions the same idea lets us add lists of changes one component at a time.

**Try it** What is the length of (6, 8)?`,
      String.raw`**Combine two moves.** Start with (2, 1), then move (−1, 3). East and west partly cancel, while both upward moves add.
$$\begin{pmatrix}2\\1\end{pmatrix}+\begin{pmatrix}-1\\3\end{pmatrix}=\begin{pmatrix}1\\4\end{pmatrix}$$
[[vector:1,4]]
Multiplying a vector by a scalar stretches or reverses it. Combining scaled vectors gives a **linear combination**.

**Try it** What is twice (2, 1) plus (−1, 3)?`,
      String.raw`**A matrix describes where the basic steps go.** Suppose one step right becomes two steps right, and one step up stays the same. Put those outputs into the columns.
$$A=\begin{pmatrix}2&0\\0&1\end{pmatrix}$$
The vector (3, 4) takes three right steps and four up steps. Its image is three times the first column plus four times the second.
$$A\begin{pmatrix}3\\4\end{pmatrix}=\begin{pmatrix}6\\4\end{pmatrix}$$
[[vector:6,4]]
**Try it** What input would produce (10, 7)?`
    ];
    const last=recent[recent.length-1] || "";
    const previous=steps.findIndex(s=>last.endsWith(s));
    let fallback = "";
    let verified = "";
    if(previous>=0 && /^(?:next|continue|go on|next lesson|show me more)[.! ]*$/.test(q)) {
        fallback = steps[previous+1] || "You've finished the short offline lesson. Try finding a dot product of two vectors, for example (2,3) and (4,5).";
    }
    if(previous>=0 && /^[\s()[\]\d,.-]+$/.test(q)) {
        const answers=["4,6","10","3,5","5,7"];
        const reasoning=["(1 + 3, 4 + 2) = (4, 6)","√(36 + 64) = 10","(4, 2) + (−1, 3) = (3, 5)","(10 ÷ 2, 7) = (5, 7)"];
        const correct=q.replace(/[\s()[\]]/g,"")===answers[previous];
        verified=(correct?"**Exactly.** ":"**Let's check it.** ")+reasoning[previous]+".";
        fallback=verified+(steps[previous+1]?"\n\n"+steps[previous+1]:"\n\nTry another example with a different starting vector.");
    }
    const pairs=Array.from(q.matchAll(/[(\[]\s*([+-]?\d+(?:\.\d+)?)\s*,\s*([+-]?\d+(?:\.\d+)?)\s*[)\]]/g),m=>[Number(m[1]),Number(m[2])]);
    if (pairs.length && pairs.length<=2 && pairs.flat().every(x=>Number.isSafeInteger(x)&&Math.abs(x)<=1000000)) {
        const [x,y]=pairs[0];
        if (pairs.length===1 && /\b(magnitude|norm|length|draw|plot|graph)\b/.test(q) && !/\b(point|line|slope|circle|l1|manhattan|distance between)\b/.test(q)) {
            const n=x*x+y*y;
            verified="**Vector ("+x+", "+y+")**\n[[vector:"+x+","+y+"]]\nUse the horizontal and vertical changes as the legs of a right triangle.\n$$\\sqrt{("+x+")^2+("+y+")^2}=\\sqrt{"+n+"}"+(Number.isInteger(Math.sqrt(n))?"="+Math.sqrt(n):"\\approx "+Number(Math.sqrt(n).toPrecision(6)))+"$$";
        }
        if (pairs.length===2 && /\bdot\b|·/.test(q)) {
            const [u,v]=pairs[1];
            verified="Multiply corresponding components, then add the products.\n$$("+x+")("+u+")+("+y+")("+v+")="+(x*u+y*v)+"$$";
        }
        if(verified && !fallback) fallback=verified;
    }
    if (!fallback && (needsLesson || /^(?:vectors?|linear algebra)\??$/.test(q))) {
        if(topic==="linear") fallback=steps[0];
        if(topic==="vector") fallback=steps[1];
    }
    // Keep shared instructions stable so follow-ups can reuse the model's KV cache.
    // Each wording scored best on its own model and worse on the other (Tests/AppEval).
    const rules=large ? "You are Athena, a friendly assistant. Answer accurately in a few plain sentences. For math or logic, reason briefly first, then give the answer. If a needed fact was not given, say so. Never invent live data."
        : "You are Athena, a friendly general assistant. Chat naturally. Reply briefly to casual messages. Start teaching with an example. Follow user format and language. Answer directly and stop once the question is answered. If a needed fact was not given, say so. Never invent live data.";
    let hint="";
    if(/\btranslate\b(?!.*\b(?:work|works|app)\b)/.test(q)) hint+="Translate into the target language, preserving speaker and tense. Output only the translation unless asked for details.\n";
    if(large && /^(?:please |can you |could you |hey,? )*(?:teach (?:me|us)|(?:give|write) (?:me |us )?an? (?:\w+ ){0,2}(?:lesson|introduction)|i want to learn|help me learn)\b/.test(q))
        hint+="Teach one short lesson in separate paragraphs. Explain the main idea simply, then work through one concrete example step by step. End with one short practice question about a new case that has one definite answer. Leave its answer out.\n";
    else if(!large && needsLesson && /\b(teach|lesson|introduction|beginner)\b/.test(q) && !/\b(weather|today|right now|live|currently)\b/.test(q)) hint+="For an introduction use 45 words.\n";
    if(large && /\b(?:quiz|test) (?:me|us)\b|\bask me (?:a|an|one|some) (?:\w+ )?questions?\b/.test(q))
        hint+="Ask one specific question now that has a single short answer, then wait. Do not give the answer.\n";
    if(large && history.length && /\bbe (?:more )?specific\b|\bmore (?:detail|details|specific|info)\b/.test(q))
        hint+="Give concrete details this time: what exactly, how it works, examples, and numbers you are sure of.\n";
    // The Plan and Explore buttons on the home screen start a message this way.
    if(large && /^help me plan\b/.test(q))
        // A recipe or a how-to needs steps. Only a schedule needs days and times.
        hint+=(/\b(?:cook|make|mak(?:e|ing)|maie|mkae|bake|grill|recipe|steak|beef|build|fix|install|set up|clean|learn how)\b/.test(q) && !/\b(?:day|week|month|schedule|trip|routine|party|budget|exam|test|study|tomorrow|tonight)s?\b/.test(q)
            ? "Give clear numbered steps in order, with exact amounts, times and temperatures where they matter. Do not split it into days. Give cooking temperatures in °F first, then the matching °C.\n"
            : "Give the plan itself in time order. Start each line with its day or time in **bold**, then say exactly what to do.\n")+
            // It knows few venues outside big cities and makes up the rest, even when told not to.
            (/\b(?:trip|travel|visit|vacation|holiday|weekend|itinerary|tour|day out|date)\b/.test(q)?"End with this exact line: I'm offline and can get place names wrong, so check each one before you go.\n":"");
    if(large && q.length<140 && !history.length && /^(?:(?:hey|ok|pls|please|can you tell me|tell me),? )*(?:h[ow]{2} (?:to|do (?:i|you|u)|can i|should i) (?:make|cook|bake|boil|grill|roast|fry|reheat|steam|poach|brew|fix|install|clean|wash|treat|build|set up|change|replace|remove|unclog|tie|take a|sew|plant|grow|prepare|assemble|connect|reset|whip)\b|(?:whats |what are |what's |give me |list )?(?:the )?(?:steps|directions|instructions|recipe) (?:to|for|on)\b)/.test(q) && !/\b(?:code|python|javascript|function|css|html|git|sql|sentence|one line|briefly|friends?|money|sure|decisions?|mind|my)\b/.test(q))
        hint+="Write a numbered list (1. 2. 3.) with each step on its own new line, with amounts, times and temperatures where they matter. For cooking give °F first, then °C, and the safe inside temperature for meat.\n";
    if(large && /^i['’]m curious about\b/.test(q))
        hint+="Give a short, lively overview with the key terms in **bold**, including one surprising fact you are sure of. Then list three specific directions to explore next, one per line, and ask which one to open.\n";
    const marking=large ? markAnswer(question,history,verdict) : {hint:""};
    hint+=marking.hint;
    if(topic || /\b(math|latex|equation|formula|integral|matrix|derivative|fraction|theorem|eigenvalues?)\b/.test(q))
        hint+="Use normal prose outside equations.\n";
    if(!/\bplot (?:of|twist|summary|hole)s?\b(?!.*[=\d])/.test(q) && /\b(?:graph|plot|diagram|visualize|flowchart)\b|\b(?:draw|sketch) (?:me )?(?:an?|the|this|that|my) (?:\w+ )?(?:picture|chart|arrow|vector|line|figure|flow|map|tree|process|triangle|circle|square)\b/.test(q))
        hint+="Optional diagram on a separate line: [[vector:3,4]] with your actual numbers or [[flow:A|B|C]] with real step names. Skip placeholders.\n";
    const chart=q.match(CHART);
    if(chart) hint+="The app draws a chart from one separate line like [["+chart[1]+":First=12|Second=7]]. Write that line with the real names and plain numbers. If the user gave no numbers, use the approximate figures you know and say they are approximate.\n";
    const fix=large && history.filter((_,i)=>i%2===0).slice(-4).reverse().find(t=>!/\?\s*$|^(?:actually|wait),? (?:what|who|when|where|why|how|is|are|can|do|does)\b/i.test(t.trim()) && /^(?:oh |oops,? |um,? )?(?:sorry|actually|wait|no,|correction|scratch that|i meant?)\b/i.test(t.trim()) || /\b(?:moved|changed|switched|pushed|rescheduled) (?:it )?(?:to|back|up)\b/i.test(t));
    if(fix) hint+="The user later said: "+JSON.stringify(fix.slice(0,240))+" If it is relevant, use it with what they said earlier.\n";
    // "Say so if a fact is missing" otherwise makes it refuse open requests and forget what it was told.
    if(large && /^(?:please |can you |could you |help me )?(?:write|create|make|plan|design|draft|give me|suggest|come up with|build|generate|compose|outline)\b/.test(q))
        hint+="Complete the whole request now, using sensible assumptions for anything not specified.\n";
    // Short answers are fast but hurt reasoning, so ask for them only on plain fact questions.
    if(large && !history.length && q.length<90 && /^(?:who|when|where|which|what|whats|what's|capital|currency|chemical|plural|largest|biggest|smallest|longest|tallest|highest|fastest|coldest|hottest)\b/.test(q) &&
       !/\d|[=^+*]|\b(?:how|why|if|explain|difference|cause[sd]?|mean|pros|average|area|derivative|chance|probability|slope|next|day|comes|weigh(?:s|t)?|heavier|error|does|my|i|i'm|should|best|ideas?|steps|directions|instructions|recipe)\b/.test(q))
        hint+="Answer in one short sentence.\n";
    // Other direct questions lose the background facts. Reasoning and open requests keep the full wording.
    else if(large && !history.length && q.length<140 && /^(?:is|are|was|were|do|does|did|can|who|when|where|which|what|whats|what's|how do (?:you|i|we) say|say|in (?:python|javascript|java|sql|css|html)|fix|git|sql|python|css|javascript|java|should i say|give me an? (?:synonym|antonym|word))\b/.test(q) &&
       !/\d|[=^+*]|\b(?:if|all|every|some|than|facing|turn|pass|passed|overtake|place|next|day|week|month|chance|probability|derivative|integrate|matrix|slope|heavier|weighs?|lighter|taller|shorter|older|younger|faster|slower|(?:left|right) of|middle|brothers?|sisters?|mother|father|mom|dad|son|daughter|wife|husband|uncle|aunt|how (?:many|much|old|long)|why|explain|write|function|code|plan|ideas?|compare|difference|pros|steps?|tips|should i (?!say)|best|causes?|happen(?:s|ed)?|works?|tell me|describe|story|recipe)\b/.test(q))
        hint+="Answer in one or two short sentences with no background facts.\n";
    const messages=recent.map((s,i)=>(i%2?"Assistant: ":"User: ")+(s.length>800?s.slice(0,250)+" … "+s.slice(-540):s)).join("\n");
    // The exercise text stays in practice mode. Only pass the facts needed here.
    const notes=verified || (needsLesson && topic==="linear" ? "Displacement (3,2) takes (1,4) to (4,6). East is +x, north is +y." :
        needsLesson && topic==="vector" ? "Translation preserves a free vector. (3,4) has length 5." : "");
    const clock=clockEvidence(q);
    // These notes were written to steady the small model. They only distract the larger one.
    const evidence=large || verified || clock ? "" : retrieve(q);
    // Keep narrow output constraints in the latest turn, never in sticky session state.
    const strict=/\b(only|nothing else|no explanation|no introduction|one digit|return a number|just the answer|no other text)\b/.test(q) && !/\b(based only|using only|only if)\b/.test(q) &&
        // "Add only the even numbers" limits the task, not the reply.
        !(large && /\bonly\b/.test(q) && !/\b(?:reply|respond|answer|return|output|print|write|say|give me)\b[^.?!]{0,30}\bonly\b|\bonly[.!]?\s*$|\b(?:nothing else|no explanation|no introduction|just the answer|no other text)\b/.test(q));
    if(q.length>60 && /[.!]\s+[^.!?]+\?\s*$/.test(q)) hint+="Use the facts provided in the message.\n";
    if(/\b(?:one|single|1)[ -]line\b/.test(q)) hint+="Return a single line with no introduction or follow-up.\n";
    // Apply exact-output instructions only to this turn, never to normal conversation.
    const compact = !/\b(?:and explain|then explain|explain why|with reasoning|with an explanation)\b/.test(q) && /\b(?:one|single|return a|answer with a) (?:word|digit|letter|number|name|character)\b|\b(?:digits?|words?|names?|letters?|numbers?|surname|value|output|result|boolean|json|answer|character|noun) only\b|\b(?:just|only) (?:a |an |the |valid |its |his |her |their )?(?:digits?|numbers?|names?|letters?|character|noun|boolean|json|output|value|result|answer)\b|\b(?:nothing else|no extra text|no other text|no explanation|yes or no(?: only)?(?=[.!?]*$))\b/.test(q);
    if(strict && !compact) hint="Output the requested value alone. No reasoning, preamble, markdown or extra text.\n";
    if(compact) {
        hint="";
        if(history.length || /\b(?:fictional|unstated|unspecified|unknown|story|according to)\b/.test(q)){
            hint="Use the latest supplied facts, even in fiction. Never guess missing details.\n";
        }
    }
    if(compact && (history.length || q.length>90) && /\b(?:who|whose)\b/.test(q) && !/\b(?:first|last|before|after|behind|ahead|most|least|than|[a-z]+est)\b/.test(q)){
        hint="Copy the person's name exactly as spelled in the text.\n";
    }
    if(compact && /\bunknown\b/.test(q) && /\b(?:unstated|unspecified|not stated|missing|not specified|if|or unknown)\b/.test(q)) {
        hint="Extract only what the text states. If it does not say, the answer is unknown.\n";
    }
    if(!compact && history.length<=2 && /\b(?:did i|what(?:'s| is| was) my|do you remember|have i|i tell you|i told you|my favorite)\b/.test(q)){
        if(!history.length && /\b(?:did i|have i)\b/.test(q)) hint+="This is the first message in this chat. There are no earlier messages here. Answer questions about this chat accordingly.\n";
    }
    if(!compact && /\b(remember|rename|renamed|change the name|now called|correction|from now on|instead of|updated name)\b/.test(q))
        hint+="Use the user's latest facts for this conversation, including fictional updates. Acknowledge requested edits in chat.\n";
    if(compact && history.length>=4 && /\b(new|current|now|updated|latest)\b/.test(q) && /\b(instead|change|changed|rename|renamed|actually|now)\b/i.test(history.at(-2))){
        hint="Use only this latest correction. Copy the answer exactly from it: "+JSON.stringify(history.at(-2).slice(-240))+"\n";
    }
    // Separate standalone knowledge questions from personal recall and data extraction.
    if(compact && !history.length && !/\b(?:story|fictional|unknown|my|mine|our|I|game|novel|imagine)\b/i.test(q)){
        if(/^(?:which|who|what)\s+(?:planet|element|country|city|continent|ocean|gas|river|animal|scientist|author|inventor|composer)\b/.test(q))
            hint+="Recall the standard textbook answer. ";
        else if(/\b(?:before|after|behind|ahead|than)\b/.test(q) && /\bwho\b/.test(q))
            hint+="Check your answer carefully before replying. ";
    }
    // Only open requests get formatting. Exact, short and worked answers keep their wording.
    if(large && !compact && !strict && !marking.hint && !/\d|[=^`]/.test(q) &&
       /^(?:please |can you |could you |hey,? )*(?:teach (?:me|us)|explain|describe|compare|tell me (?:about|how|why)|how (?:do|does|can|should|to)\b|why (?:do|does|is|are|did|was|were)\b|what (?:causes|happens|are the (?:pros|steps|stages|differences|main|types|parts|causes|benefits))|what(?:'s| is) the difference|give me (?:\w+ )?(?:tips|ideas)|help me (?:understand|learn|study|plan)|(?:\w+ )?tips (?:for|on))/.test(q) &&
       !/\b(?:words?|sentences?|lines?|paragraphs?|brief|briefly|short|quick|poem|story|email|essay|letter|translate|say|spell|pronounce|plain text|formatting|markdown|bold|bullets?|lists?|table|many|much|old|long|far|tall|my name)\b/.test(q))
        hint+="Format the answer: put the key terms in **bold**, and write steps or separate points as a list, one per line.\n";
    // "A few plain sentences" cost a quarter of the MATH test. Real problems get room to be worked out, everyday questions stay short.
    const worked=large && !compact && !strict && !marking.hint && hardProblem(question);
    const now=new Date();
    // A puzzle that sets its own day must not be given today's date.
    const today=large && !/\bif (?:today|tomorrow|yesterday|the day)\b|^\W*(?!(?:hi|hey|hello|ok|okay|thanks)\b)\S+(?: \S+){2,}\. /.test(q) && !(history.length && /^\W*(?:and |so )?(?:in )?(?:what|which) (?:year|day|month|date)(?: (?:was|is) (?:that|it|this))?\W*$/.test(q)) && /\b(?:what day(?= (?:of the week )?(?:is (?:it|today|tomorrow|christmas|thanksgiving|halloween|easter|new year)|was yesterday)\b|\W*$)|(?:what|whats|what's) (?:is )?(?:the |today'?s )?(?:date|time|day|year|month)(?= (?:is it|it is|today|now|right now|rn|are we)\b|\W*$)|today'?s date|what time(?: is it| it is|(?=\W*$)| right now| rn)|days? (?:until|till|since)|how (?:many|much) (?:more )?days? (?:to|left)|how long (?:until|till)|this year|current (?:year|date|time))\b/.test(q)
        ? "It is now "+now.toLocaleString("en-US",{weekday:"long",year:"numeric",month:"long",day:"numeric",hour:"numeric",minute:"2-digit"})+" on this device.\n" : "";
    const current=earlierContext(q,history,large)+today+clock+(evidence?"Relevant principle: "+evidence+"\nBase the explanation on this principle. Avoid unsupported specifics.\n":"")+hint+(notes?"Checked example: "+notes+"\n":"")+
      (topic==="linear"?"Subject: linear algebra\n":"")+question;
    const prompt=(messages?"Recent dialogue:\n"+messages.slice(-2100)+"\n":"")+current;
    let tool=(compact||strict) ? exactComputation(tidy) : null;
    const everyday=tool || marking.hint ? null : drawingTool(tidy,history) || romanTool(tidy,history) || everydayTool(tidy);
    if(everyday) tool={kind:everyday.kind,text:compact||strict ? everyday.short || everyday.text : everyday.text};
    return {tool,worked,answering:Boolean(marking.hint),check:marking.check||"",compact,rules:compact ? "You are a precise assistant. Respond in the shortest possible form matching the user request. Do not include extra text or formatting." : worked ? "You are a helpful assistant. Work through the problem step by step, check your work, then end with the final answer on its own line." : rules,prompt,fallback,current};
}
if(typeof module!=="undefined") module.exports=planTurn;
// BEGIN FITTED CONTEXT
const contexts=[["Earth’s axial tilt changes daylight length and solar angle over its orbit. Northern summer is around June, southern summer around December. Distance to the Sun does not drive seasons.",{"changing":0.1701,"seasons":0.4501,"opposite":0.1701,"hemispheres":0.1701,"winter":0.2947,"summer":0.2947,"reversed":0.1701,"southern":0.2406,"northern":0.1701,"earth":0.2406,"sunlight":0.1266,"axial":0.1701,"tilt":0.2406,"december":0.1701,"south":0.1701,"june":0.1701,"hemisphere":0.1701,"seasonal":0.1701,"daylight":0.1701,"equator":0.1701,"different":0.1701,"countries":0.1701}],["Sliding both endpoints by the same amount changes only their positions. The difference head minus tail, length and direction all stay identical.",{"move":0.3103,"arrow":0.3801,"turning":0.2194,"slide":0.2194,"vector":0.3265,"length":0.2194,"translate":0.2194,"translating":0.2194,"vectors":0.1633,"starting":0.2194,"position":0.2194,"shift":0.2194,"both":0.2194,"endpoints":0.2194,"direction":0.2194,"magnitude":0.2194,"location":0.2194}],["Linear independence means only the zero coefficients give the zero vector. A nonzero solution to Ax=0 means the columns are dependent. Check pivot columns.",{"linear":0.3797,"independence":0.2825,"linearly":0.3797,"independent":0.2825,"columns":0.465,"dependent":0.3797,"vectors":0.2825,"matrix":0.1997,"dependence":0.2685}],["Projection of x onto a nonzero u equals (x dot u)/(u dot u) times u. Residual is perpendicular. For a subspace use an orthonormal basis and sum the projections.",{"orthogonal":0.3639,"projection":0.3639,"project":0.3639,"onto":0.3639,"vector":0.2707,"projecting":0.2573,"formula":0.2573,"perpendicular":0.2573,"residual":0.2573,"projections":0.2573,"subspace":0.2573}],["An eigenvector v must be nonzero and satisfy Av=lambda v. Zero can be an eigenvalue. In an eigenbasis each coefficient is multiplied by the corresponding eigenvalue to the kth power under A^k.",{"eigenvectors":0.4161,"eigenvalue":0.2942,"eigenvalues":0.4161,"matrix":0.2189,"powers":0.2942,"eigenvector":0.2942,"definition":0.2942,"diagonalization":0.2942,"eigenbasis":0.4161}],["Use a terminating base case and a recursive call with a strictly smaller remaining problem. Check the base case before recursing and trace a small input.",{"recursive":0.4804,"function":0.2774,"recursion":0.4804,"method":0.2774,"calls":0.2774,"java":0.2774,"recurse":0.2774,"base":0.2774,"case":0.2774}],["In a vacuum all objects near Earth fall with the same gravitational acceleration regardless of mass. Air resistance depends on speed, shape and size.",{"falling":0.3974,"vacuum":0.2294,"heavier":0.3244,"fall":0.3974,"faster":0.2294,"objects":0.3244,"mass":0.2294,"feather":0.2294,"hammer":0.2294,"gravity":0.2294,"free":0.2294,"acceleration":0.2294,"resistance":0.2294}],["The Moon reflects sunlight. Phases change as the visible fraction of the sunlit half changes with orbital geometry. A lunar eclipse requires a full moon near a node of its tilted orbit, so most full moons miss Earth’s shadow.",{"moon":0.5164,"phases":0.4472,"waxing":0.2582,"waning":0.2582,"crescent":0.2582,"lunar":0.3651,"shape":0.2582,"eclipse":0.2582,"shadow":0.2582}],["Photosynthesis stores light energy in chemical bonds using carbon dioxide and water. Released oxygen comes from splitting water. Plants also respire.",{"photosynthesis":0.5433,"plants":0.4705,"oxygen":0.3841,"sunlight":0.2021,"produce":0.2716,"plant":0.2716,"light":0.2716,"reactions":0.2716}],["For independent events multiply probabilities for both. For either event add probabilities and subtract the intersection. Mutually exclusive positive-probability events are not independent.",{"independent":0.2957,"events":0.4868,"mutually":0.281,"exclusive":0.281,"probability":0.5621,"disjoint":0.281,"intersection":0.281,"independence":0.2091}],["A correlation can reflect confounding or reverse causation. An association alone cannot establish cause. Compare with a controlled experiment.",{"correlation":0.5774,"causation":0.5,"imply":0.2887,"confounding":0.2887,"variables":0.2887,"causal":0.2887,"relationship":0.2887}],["In binary search on sorted input, compare the midpoint and discard the impossible half. Update past the midpoint to ensure termination. Time O(log n).",{"binary":0.6202,"search":0.5547,"searching":0.2774,"complexity":0.2774,"algorithm":0.2774,"sorted":0.2774}],["At constant temperature and amount of ideal gas, pressure times volume is constant. Use absolute pressure, and kelvin for temperature comparisons.",{"boyles":0.3162,"pressure":0.4472,"volume":0.4472,"ideal":0.3162,"compression":0.3162,"constant":0.3162,"temperature":0.3162,"boyle":0.3162}],["In ordinary forward time, 60 minutes make one hour. Carry full hours, then wrap the hour at noon or midnight. Keep units consistent.",{"elapsed":0.2582,"time":0.3651,"minutes":0.6325,"later":0.2582,"travel":0.2582,"trip":0.2582,"arrival":0.2582,"arrive":0.3651}]];
function features(q){
 const words=q.toLowerCase().match(/[a-z]{4,}/g)||[];
 return [...new Set(words.filter(w=>!['what','with','this','that','teach','explain','about','does','please','could','from','without','example','change','changes','when'].includes(w)))];
}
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
