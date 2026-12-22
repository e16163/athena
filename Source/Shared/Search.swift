import Foundation

struct Passage: Codable, Hashable {
    var source: String
    var text: String
}
func tokens(_ s:String) -> [String] {
    s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
}
func plain(_ t:String) -> String {
    if t.utf8.allSatisfy({$0<128}) {return t}
    return t.folding(options:.diacriticInsensitive,locale:Locale(identifier:"vi")).replacingOccurrences(of:"đ",with:"d")
}
struct Terms {
    let words: Set<String>
    let pairs: Set<String>
    let original: Set<String>
    init(_ text:String) {
        let a = tokens(text), b = a.map(plain)
        original = Set(a).subtracting(b)
        words = Set(b)
        pairs = Set(zip(b,b.dropFirst()).map { $0+" "+$1 })
    }
}
struct Index {
    var docs:[Passage]
    var postings = [String:[(Int,Int)]]()
    var sizes = [Int]()
    var lines = [[(String,Terms)]]()
    var avg = 1.0
    init(_ docs:[Passage]) {
        self.docs = docs
        for (i,d) in docs.enumerated() {
            let words=tokens(d.text).map(plain)
            sizes.append(words.count)
            let counts=words.reduce(into:[String:Int]()){ $0[$1,default:0] += 1 }
            for (w,f) in counts { postings[w,default:[]].append((i,f)) }
            lines.append(d.text.replacingOccurrences(of:"(?<=[.!?])\\s+",with:"\n",options:.regularExpression).components(separatedBy:"\n").filter{!$0.isEmpty}.map{($0,Terms($0))})
        }
        avg = max(1,Double(sizes.reduce(0,+))/Double(max(1,sizes.count)))
    }
    func search(_ query:String) -> ([Int],[Passage]) {
        let q = Terms(String(query.prefix(600)))
        var scores = [Double](repeating:0,count:docs.count)
        var candidates=[Int]()
        let n = Double(docs.count)
        var idfs = [String:Double]()
        for w in q.words.sorted() {
            guard let ids = postings[w] else {continue}
            let df = Double(ids.count)
            idfs[w] = log((n+1)/(df+1))
            let weight = max(0.000001,log((n-df+0.5)/(df+0.5)))
            for (i,count) in ids {
                let f = Double(count)
                if scores[i]==0 {candidates.append(i)}
                scores[i] += weight*f*2.2/(f+1.2*(0.25+0.75*Double(sizes[i])/avg))
            }
        }
        var top=[Int]()
        for id in candidates {
            let value=scores[id]
            if top.count==3 && (value<scores[top[2]] || (value==scores[top[2]] && id>top[2])) {continue}
            let position=top.firstIndex { value > scores[$0] || (value==scores[$0] && id<$0) } ?? top.count
            top.insert(id,at:position)
            if top.count>3 {top.removeLast()}
        }
        let marked = q.original
        var choices = [(Double,Passage)]()
        for i in top {
            for (s,t) in lines[i] {
                let common = t.words.intersection(q.words)
                guard !common.isEmpty else {continue}
                let base = common.sorted().reduce(0.0){$0+(idfs[$1] ?? 0)}
                let extra = 2*t.pairs.intersection(q.pairs).count + marked.intersection(t.original).count
                choices.append((base+Double(extra),Passage(source:docs[i].source,text:s)))
            }
        }
        return (top,choices.sorted{$0.0 > $1.0}.prefix(2).map{$0.1})
    }
}
