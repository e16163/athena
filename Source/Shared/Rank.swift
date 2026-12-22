import Foundation
// Keep the source sentence with its immediate context for pronouns, definitions and units.
func expanded(_ q:String, _ idx:Index) -> [Passage] {
    let (hits,quotes)=idx.search(q)
    guard !hits.isEmpty else{return []}
    let keys=Set(tokens(q).map(plain)).subtracting(Set("the a of how who that why an does and or is where what on in by did with can do this are to about".split(separator:" ").map(String.init)))
    var seen=Set<String>()
    var result=[Passage]()
    for i in hits {
        let doc=idx.docs[i]
        guard !keys.isDisjoint(with:Set(tokens(doc.text).map(plain))),seen.insert(doc.text).inserted else{continue}
        if doc.text.count<=620 {result.append(doc)}
        else {
            let best=quotes.first{$0.source==doc.source && doc.text.contains($0.text)}
            let offset=best.flatMap{doc.text.range(of:$0.text)?.lowerBound} ?? doc.text.startIndex
            let start=doc.text.index(offset,offsetBy:-140,limitedBy:doc.text.startIndex) ?? doc.text.startIndex
            result.append(Passage(source:doc.source,text:String(doc.text[start...].prefix(620))))
        }
        if result.count==2 {break}
    }
    return result
}

func selective(_ q:String,_ idx:Index)->[Passage] {
    guard let first=expanded(q,idx).first else{return []}
    let words=Set(tokens(q).map(plain)).filter { $0.count>2 && (idx.postings[$0]?.count ?? 0) <= max(1,idx.docs.count/8) }
    let common=words.intersection(Set(tokens(first.text).map(plain)))
    return common.count>=2 || (common.count==1 && words.count<=2 && (common.first?.count ?? 0)>=6) ? [first] : []
}
