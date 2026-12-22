import Foundation
@main struct Check {
    static func main() throws {
        let url=URL(fileURLWithPath:"Knowledge.json")
        let lib=Reference(url:url)
        let d=try JSONDecoder().decode([String:[[String]]].self,from:Data(contentsOf:url))
        let raw=try JSONDecoder().decode([[String]].self,from:Data(contentsOf:URL(fileURLWithPath:"Tests/baseline.json")))
        var counts=[String:[Int]]()
        var misses=[String]()
        func check(_ kind:String,_ question:String,_ answer:String) {
            let result=lib.lookup(question)?.0 ?? ""
            let good=Reference.key(result)==Reference.key(answer)
            counts[kind,default:[0,0]][1]+=1
            if good {counts[kind]![0]+=1}
            else {misses.append(question+" -> "+result+" expected "+answer)}
        }
        let t=ProcessInfo.processInfo.systemUptime
        for c in raw {check("paired "+c[0],c[1],c[2])}
        print("368 normalized lookups ms",1000*(ProcessInfo.processInfo.systemUptime-t))
        for e in d["elems"]! {
            for q in ["How many protons does \(e[2]) have?","\(e[2]) atomic number","atomic number of \(e[1])","What’s the number of protons in \(e[2])?"]{check("chemistry",q,e[0])}
            for q in ["Symbol of \(e[2])","\(e[2])'s chemical symbol","Can you tell me the symbol for \(e[2])?"]{check("chemistry",q,e[1])}
            for q in ["Element \(e[0])","Which element has the symbol \(e[1])?","Which element has atomic number \(e[0])?"]{check("reverse",q,e[2])}
            if e[3] != "—" {check("weight","Atomic weight of "+e[2],e[3])}
        }
        for g in d["geo"]! {
            for q in ["\(g[0])'s capital","Name the capital city of \(g[0]).","Can you tell me the capital of \(g[0])?"]{check("geo",q,g[1])}
        }
        for c in d["cons"]! {check("physics","What is the value of the "+c[0]+"?",c[1]+" "+c[3])}
        let controls=["Why does iron rust?","What is the capital of Mars?","What was the capital of Japan in 1700?","Why is the capital of France Paris?","Which element has atomic number 119?","Which capital of Georgia is in the USA?","Is the capital of Spain Paris?","How many protons does mercury lose?","What is the chemical symbol for water?","What is the atomic number of oxygen and iron?","What is the mass of an oxygen molecule?","What is the capital of South Africa?"]
        for q in controls {check("should bypass lookup",q,"")}
        for k in counts.keys.sorted(){print(k,counts[k]!)}
        print("misses",misses.count,misses.prefix(12))
    }
}
