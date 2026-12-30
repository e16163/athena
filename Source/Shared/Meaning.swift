import Foundation
import MLX
import MLXNN
/// Turns a sentence into a vector, so a question finds the page that means the same thing. BERT, bge-small.
final class Meaning {
    static let shared=Bundle.main.url(forResource:"Meaning",withExtension:nil).flatMap(Meaning.init)
    /// An iPhone closes an app that uses the graphics chip in the background. The search goes by words alone then.
    nonisolated(unsafe) static var resting=false
    private let w:[String:MLXArray],vocab:[String:Int32],index:Data
    init?(_ folder:URL) {
        guard let raw=try? loadArrays(url:folder.appending(path:"model.safetensors")),let v=try? String(contentsOf:folder.appending(path:"vocab.txt"),encoding:.utf8) ,let pages=try? Data(contentsOf:folder.appending(path:"pages.bin"),options:.alwaysMapped) else{return nil}
        index=pages
        w=Self.full(raw)
        vocab=Dictionary(v.components(separatedBy:"\n").enumerated().map{($1,Int32($0))},uniquingKeysWith:{a,_ in a})
    }
    /// The big tables may be stored in 8 bits with one scale for each row, a quarter of the size.
    static func full(_ raw:[String:MLXArray])->[String:MLXArray] {
        Dictionary(uniqueKeysWithValues:raw.filter{!$0.key.hasSuffix("position_ids") && !$0.key.hasSuffix(".scale")}.map{k,v in (k,(raw[k+".scale"].map{v.asType(.float32)*$0} ?? v).asType(.float16))})
    }
    /// WordPiece: lower case, no accents, punctuation apart, then the longest known pieces.
    func tokens(_ t:String,_ most:Int)->[Int32] {
        var words=[String](),now=""
        for u in t.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            if u.properties.generalCategory == .nonspacingMark {continue}
            if u.properties.isWhitespace {if !now.isEmpty {words.append(now);now=""};continue}
            let c=u.properties.generalCategory
            let mark:[Unicode.GeneralCategory]=[.dashPunctuation,.openPunctuation,.closePunctuation,.initialPunctuation,.finalPunctuation,.connectorPunctuation,.otherPunctuation]
            if mark.contains(c) || (u.isASCII && !(48...57).contains(u.value) && !(97...122).contains(u.value)) || (0x4E00...0x9FFF).contains(u.value) {if !now.isEmpty {words.append(now);now=""};words.append(String(u))} else {now.unicodeScalars.append(u)}
        }
        if !now.isEmpty {words.append(now)}
        var out:[Int32]=[101]
        for word in words where out.count<most-1 {
            let c=Array(word);var i=0,own=[Int32]()
            if c.count>100 {out.append(100);continue}
            while i<c.count {
                var j=c.count,found:Int32?
                while j>i {if let k=vocab[(i>0 ? "##":"")+String(c[i..<j])] {found=k;break};j-=1}
                guard let f=found else{own=[100];break}
                own.append(f);i=j
            }
            out+=own
        }
        return Array(out.prefix(most-1))+[102]
    }
    func vectors(_ all:[[Int32]])->MLXArray {
        let n=all.map(\.count).max() ?? 2,b=all.count
        let ids=MLXArray(all.flatMap{$0+[Int32](repeating:0,count:n-$0.count)},[b,n])
        let gone=MLXArray(all.flatMap{[Float](repeating:0,count:$0.count)+[Float](repeating:-1e4,count:n-$0.count)},[b,1,1,n]).asType(.float16)
        func norm(_ x:MLXArray,_ k:String)->MLXArray {MLXFast.layerNorm(x,weight:w[k+".LayerNorm.weight"],bias:w[k+".LayerNorm.bias"],eps:1e-12)}
        func line(_ x:MLXArray,_ k:String)->MLXArray {addMM(w[k+".bias"]!,x,w[k+".weight"]!.T)}
        var x=norm(w["embeddings.word_embeddings.weight"]![ids]+w["embeddings.position_embeddings.weight"]![0..<n]+w["embeddings.token_type_embeddings.weight"]![0],"embeddings")
        for i in 0..<12 {
            let k="encoder.layer.\(i)."
            func heads(_ n2:String)->MLXArray {line(x,k+"attention.self."+n2).reshaped(b,n,12,32).transposed(0,2,1,3)}
            let a=MLXFast.scaledDotProductAttention(queries:heads("query"),keys:heads("key"),values:heads("value"),scale:1/Float(32).squareRoot(),mask:gone).transposed(0,2,1,3).reshaped(b,n,384)
            x=norm(x+line(a,k+"attention.output.dense"),k+"attention.output")
            x=norm(x+line(gelu(line(x,k+"intermediate.dense")),k+"output.dense"),k+"output")
        }
        let c=x[0...,0].asType(.float32)
        return c/sqrt((c*c).sum(axis:-1,keepDims:true))
    }
    func question(_ q:String)->[Float] {Self.resting ? []:vectors([tokens("Represent this sentence for searching relevant passages: "+q,128)])[0].asArray(Float.self)}
    /// The pages closest in meaning. Page n is 48 bytes at (n-1)*48, one bit a dimension.
    func pages(_ q:[Float],_ most:Int,first:Int?=nil)->[Int64] {
        guard q.count==384 else{return []}
        var table=[Float](repeating:0,count:48*256)
        for b in 0..<48 {for c in 0..<256 {for d in 0..<8 {table[b*256+c]+=(c>>d)&1==1 ? q[b*8+d]:-q[b*8+d]}}}
        let n=min(first ?? .max,index.count/48),part=4,size=(n+part-1)/part,lock=NSLock();var all=[(Float,Int)]()
        index.withUnsafeBytes{p in table.withUnsafeBufferPointer{t in DispatchQueue.concurrentPerform(iterations:part){k in
            var top=[(Float,Int)](),floor = -Float.infinity
            for i in k*size..<min(n,(k+1)*size) {
                var s:Float=0
                for b in 0..<48 {s+=t[b*256+Int(p[i*48+b])]}
                if s>floor {top.append((s,i));if top.count>=200 {top.sort{$0.0>$1.0};top.removeLast(top.count-most);floor=top.last!.0}}
            }
            lock.lock();all+=top;lock.unlock()
        }}}
        return all.sorted{$0.0>$1.0}.prefix(most).map{Int64($0.1+1)}
    }
}
