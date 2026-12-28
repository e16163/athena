import Foundation
import MLX
import MLXNN
/// Reads the question and a line together and scores how well the line answers it. ms-marco-MiniLM-L6-v2.
extension Meaning {
    static let judge=Bundle.main.url(forResource:"Rerank",withExtension:nil).flatMap{try? loadArrays(url:$0.appending(path:"model.safetensors"))}.map{Dictionary(uniqueKeysWithValues:full($0).map{($0.key.replacingOccurrences(of:"bert.",with:""),$0.value)})}
    func scores(_ q:String,_ lines:[String])->[Float] {
        guard !Self.resting,let w=Self.judge,!lines.isEmpty else{return []}
        let a=tokens(q,128),sets=lines.map{Array(tokens($0,120).dropFirst())}
        // Similar lengths together, so short lines are not padded to the longest.
        let order=sets.indices.sorted{sets[$0].count<sets[$1].count};var out=[Float](repeating:0,count:lines.count)
        for s in stride(from:0,to:order.count,by:32) {
            let g=Array(order[s..<min(order.count,s+32)]),r=pass(w,a,g.map{sets[$0]}).asArray(Float.self)
            for (k,i) in g.enumerated() {out[i]=r[k]}
        }
        return out
    }
    private func pass(_ w:[String:MLXArray],_ q:[Int32],_ lines:[[Int32]])->MLXArray {
        let n=q.count+(lines.map(\.count).max() ?? 0),b=lines.count
        var flat=[Int32](),types=[Int32](),hide=[Float]()
        for l in lines {
            let rest=n-q.count-l.count
            flat+=q;flat+=l;flat+=[Int32](repeating:0,count:rest)
            types+=[Int32](repeating:0,count:q.count);types+=[Int32](repeating:1,count:l.count);types+=[Int32](repeating:0,count:rest)
            hide+=[Float](repeating:0,count:n-rest);hide+=[Float](repeating:-1e4,count:rest)
        }
        let ids=MLXArray(flat,[b,n]),kind=MLXArray(types,[b,n]),gone=MLXArray(hide,[b,1,1,n]).asType(.float16)
        func norm(_ x:MLXArray,_ k:String)->MLXArray {MLXFast.layerNorm(x,weight:w[k+".LayerNorm.weight"],bias:w[k+".LayerNorm.bias"],eps:1e-12)}
        func line(_ x:MLXArray,_ k:String)->MLXArray {addMM(w[k+".bias"]!,x,w[k+".weight"]!.T)}
        var x=norm(w["embeddings.word_embeddings.weight"]![ids]+w["embeddings.position_embeddings.weight"]![0..<n]+w["embeddings.token_type_embeddings.weight"]![kind],"embeddings")
        for i in 0..<6 {
            let k="encoder.layer.\(i)."
            func heads(_ s:String)->MLXArray {line(x,k+"attention.self."+s).reshaped(b,n,12,32).transposed(0,2,1,3)}
            let a=MLXFast.scaledDotProductAttention(queries:heads("query"),keys:heads("key"),values:heads("value"),scale:1/Float(32).squareRoot(),mask:gone).transposed(0,2,1,3).reshaped(b,n,384)
            x=norm(x+line(a,k+"attention.output.dense"),k+"attention.output")
            x=norm(x+line(gelu(line(x,k+"intermediate.dense")),k+"output.dense"),k+"output")
        }
        return line(tanh(line(x[0...,0],"pooler.dense")),"classifier")[0...,0].asType(.float32)
    }
}
