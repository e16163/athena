// Developer-only. A small model learns the word probabilities of a better one (Recover-LoRA, arXiv 2606.04238).
// Distill teach <model dir> <adapter dir> <rows.json> <out dir>
// Distill learn <model dir> <seed adapter dir> <taught dir> <out dir> <rate>
// Rows are {"prompt","answer"}. An empty answer is written by the teacher. The two steps are separate so that
// only one model is in memory at a time.
import Foundation
import MLX
import MLXLMCommon
import MLXNN
import MLXOptimizers
import MLXVLM

struct Row:Codable {let prompt:String,answer:String}
let top=32

@main struct Distill {
    static func cool() {while ProcessInfo.processInfo.thermalState.rawValue>=2 {usleep(5_000_000)}}
    static func main() async throws {
        let a=CommandLine.arguments,seed=URL(fileURLWithPath:a[3]),out=URL(fileURLWithPath:a[5],isDirectory:true)
        try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
        Memory.cacheLimit=700_000_000
        let settings=try JSONDecoder().decode(LoRAConfiguration.self,from:Data(contentsOf:seed.appending(path:"adapter_config.json")))
        let container=try await VLMModelFactory.shared.loadContainer(from:URL(fileURLWithPath:a[2]),using:LocalVocabulary())
        try await container.perform{context in
            try adapt(context.model,settings,seed:seed)
            if a[1]=="teach" {try teach(context,rows:JSONDecoder().decode([Row].self,from:Data(contentsOf:URL(fileURLWithPath:a[4]))),out:out)}
            else {try learn(context.model,settings,taught:URL(fileURLWithPath:a[4]),out:out,rate:Float(a[6])!)}
        }
    }
    static func chances(_ model:Module,_ x:MLXArray,_ start:Int)->MLXArray {
        let logits=(model as! any LanguageModel)(LMInput.Text(tokens:x[0...,0..<(x.dim(1)-1)]),cache:nil,state:nil).logits
        return logSoftmax(logits[0,(start-1)...].asType(.float32),axis:-1)
    }
    static func teach(_ context:ModelContext,rows:[Row],out:URL) throws {
        let began=Date()
        var saved=[String:MLXArray](),words=0
        for (i,r) in rows.enumerated() {
            cool()
            let p=context.tokenizer.encode(text:r.prompt,addSpecialTokens:false)
            var answer=r.answer
            if answer.isEmpty {
                let result:GenerateResult=try generate(input:LMInput(tokens:MLXArray(p.map(Int32.init))),parameters:GenerateParameters(maxTokens:160,temperature:0),context:context){(_:[Int]) in .more}
                answer=result.output
            }
            var t=context.tokenizer.encode(text:answer,addSpecialTokens:false)
            // A reply that ran out of room has no real ending to learn.
            if t.count<158 {t+=context.tokenizer.encode(text:"<|im_end|>",addSpecialTokens:false)}
            let x=MLXArray((p+t).map(Int32.init)).reshaped(1,-1)
            let all=chances(context.model,x,p.count)
            let ids=argPartition(-all,kth:top-1,axis:-1)[0...,0..<top].asType(.int32)
            let best=takeAlong(all,ids,axis:-1).asType(.float16)
            eval(ids,best)
            saved["\(i).x"]=x;saved["\(i).ids"]=ids;saved["\(i).p"]=best;saved["\(i).n"]=MLXArray(Int32(p.count))
            words+=t.count
            if (i+1)%250==0 || i+1==rows.count {
                try MLX.save(arrays:saved,url:out.appending(path:String(format:"part%03d.safetensors",i/250)))
                saved=[:]
                print("taught",i+1,"of",rows.count,"tokens",words,"seconds",Int(Date().timeIntervalSince(began)),"peak GB",Double(Memory.peakMemory)/1e9);fflush(stdout)
            }
            Memory.clearCache()
        }
    }
    static func learn(_ model:any LanguageModel,_ settings:LoRAConfiguration,taught:URL,out:URL,rate:Float) throws {
        struct Lesson {let x,ids,p:MLXArray,n:Int}
        var lessons=[Lesson]()
        for file in try FileManager.default.contentsOfDirectory(at:taught,includingPropertiesForKeys:nil).filter({$0.pathExtension=="safetensors"}).sorted(by:{$0.path<$1.path}) {
            let d=try MLX.loadArrays(url:file)
            for key in d.keys.filter({$0.hasSuffix(".x")}).sorted() {
                let k=key.dropLast(2)
                lessons.append(Lesson(x:d[key]!,ids:d["\(k).ids"]!,p:d["\(k).p"]!.asType(.float32),n:d["\(k).n"]!.item(Int.self)))
            }
        }
        // How far the student's word probabilities are from the teacher's. Words outside the top 32 count as one.
        func gap(_ m:Module,_ l:Lesson)->MLXArray {
            let q=takeAlong(chances(m,l.x,l.n),l.ids,axis:-1),chance=exp(l.p)
            let rest=clip(1-chance.sum(axis:-1),min:1e-6),mine=clip(1-exp(q).sum(axis:-1),min:1e-6)
            return ((chance*(l.p-q)).sum(axis:-1)+rest*(log(rest)-log(mine))).mean()
        }
        let held=stride(from:0,to:lessons.count,by:max(20,lessons.count/80)).map{lessons[$0]}
        let kept=Set(held.map{ObjectIdentifier($0.x)})
        let training=lessons.filter{!kept.contains(ObjectIdentifier($0.x))}
        func check()->Float {
            model.train(false);defer{model.train()}
            return held.map{let v=gap(model,$0).item(Float.self);Memory.clearCache();return v}.reduce(0,+)/Float(held.count)
        }
        func save(_ name:String) throws {
            let to=out.appending(path:name);try FileManager.default.createDirectory(at:to,withIntermediateDirectories:true)
            try MLX.save(arrays:Dictionary(uniqueKeysWithValues:model.trainableParameters().flattened()),url:to.appending(path:"adapters.safetensors"))
            try JSONEncoder().encode(settings).write(to:to.appending(path:"adapter_config.json"))
        }
        srand48(7)
        let order=training.indices.map{($0,drand48())}.sorted{$0.1<$1.1}.map{$0.0},steps=order.count,began=Date()
        print("lessons",steps,"held",held.count,"step 0 gap",check());fflush(stdout)
        let optimizer=AdamW(learningRate:rate,weightDecay:0.01)
        var total:Float=0
        for (i,pick) in order.enumerated() {
            cool()
            let l=training[pick],run=valueAndGrad(model:model){m,_ in [gap(m,l)]}
            optimizer.learningRate=rate*min(1,Float(i+1)/40)*(1-0.97*Float(i)/Float(steps))
            let (value,grads)=run(model,[l.x])
            optimizer.update(model:model,gradients:clipGradNorm(gradients:grads,maxNorm:1).0)
            eval(model,optimizer,value[0]);total+=value[0].item(Float.self)
            guard total.isFinite else{fatalError("training became unstable")}
            if (i+1)%50==0 {print("step",i+1,"gap",total/50,"seconds",Int(Date().timeIntervalSince(began)),"peak GB",Double(Memory.peakMemory)/1e9);total=0;fflush(stdout)}
            if (i+1)%max(500,steps/5)==0 || i+1==steps {print("step",i+1,"held gap",check());try save("step\(i+1)");fflush(stdout)}
        }
    }
}
