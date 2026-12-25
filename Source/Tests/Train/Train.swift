// Developer-only. LoRA training for the bundled Qwen3.5 model, fully offline.
// usage: Train <model dir> <train.json> <valid.json> <out dir> <steps> <layers> <rank> <rate> [seed adapter dir]
// 0 steps only prints the validation loss.
// Rows are {"prompt": text ending where the reply begins, "answer": reply}. Only the reply is learned.
import Foundation
import MLX
import MLXLMCommon
import MLXNN
import MLXOptimizers
import MLXVLM

// Rows with a rejected reply teach the model to prefer the answer over it (DPO plus the usual loss, arXiv 2404.19733).
struct Row:Codable {let prompt:String,answer:String,rejected:String?}

@main struct Train {
    static func main() async throws {
        let a=CommandLine.arguments
        func rows(_ path:String) throws->[Row] {try JSONDecoder().decode([Row].self,from:Data(contentsOf:URL(fileURLWithPath:path)))}
        let training=try rows(a[2]),holdout=try rows(a[3]),out=URL(fileURLWithPath:a[4],isDirectory:true)
        let steps=Int(a[5])!,layers=Int(a[6])!,rank=Int(a[7])!,rate=Float(a[8])!
        try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
        Memory.cacheLimit=1_000_000_000
        MLXRandom.seed(7)
        let container=try await VLMModelFactory.shared.loadContainer(from:URL(fileURLWithPath:a[1]),using:LocalVocabulary())
        try await container.perform {context in
            let model=context.model,tokenizer=context.tokenizer
            func ids(_ r:Row)->(MLXArray,Int) {
                let p=tokenizer.encode(text:r.prompt,addSpecialTokens:false),t=tokenizer.encode(text:r.answer+"<|im_end|>",addSpecialTokens:false)
                return (MLXArray((p+t).map(Int32.init)).reshaped(1,-1),p.count)
            }
            let settings=LoRAConfiguration(numLayers:layers,loraParameters:.init(rank:rank,scale:2,keys:["self_attn.q_proj","self_attn.v_proj","self_attn.o_proj","linear_attn.out_proj","mlp.gate_proj","mlp.up_proj","mlp.down_proj"]))
            try adapt(model,settings,seed:a.count>9 ? URL(fileURLWithPath:a[9]) : nil)
            print("trainable values",model.trainableParameters().flattened().reduce(0){$0+$1.1.size})
            func loss(_ m:Module,_ x:MLXArray,_ start:Int)->MLXArray {
                let logits=(m as! any LanguageModel)(LMInput.Text(tokens:x[0...,0..<(x.dim(1)-1)]),cache:nil,state:nil).logits
                return crossEntropy(logits:logits[0...,(start-1)...].asType(.float32),targets:x[0...,start...],reduction:.mean)
            }
            func side(_ r:Row,_ reply:String)->(MLXArray,Int) {ids(Row(prompt:r.prompt,answer:reply,rejected:nil))}
            func score(_ m:Module,_ x:MLXArray,_ start:Int)->MLXArray {-loss(m,x,start)*Float(x.dim(1)-start)}
            // How far the starting model already prefers each answer. Training is measured against this.
            let before=training.map{r->Float in
                guard let bad=r.rejected else{return 0}
                let (x,n)=ids(r),(y,k)=side(r,bad),v=(score(model,x,n)-score(model,y,k)).item(Float.self)
                Memory.clearCache();return v
            }
            func check()->Float {
                model.train(false);defer{model.train()}
                return holdout.map{r in let (x,n)=ids(r);let v=loss(model,x,n).item(Float.self);Memory.clearCache();return v}.reduce(0,+)/Float(max(1,holdout.count))
            }
            func save(_ name:String) throws {
                let to=out.appending(path:name);try FileManager.default.createDirectory(at:to,withIntermediateDirectories:true)
                try MLX.save(arrays:Dictionary(uniqueKeysWithValues:model.trainableParameters().flattened()),url:to.appending(path:"adapters.safetensors"))
                try JSONEncoder().encode(settings).write(to:to.appending(path:"adapter_config.json"))
            }
            let optimizer=AdamW(learningRate:rate,weightDecay:0.01)
            print("step 0 holdout",check());fflush(stdout)
            let pause=max(200,steps/6)
            srand48(7)
            var order=[Int](),total:Float=0,start=Date()
            model.train()
            for step in stride(from:1,through:steps,by:1) {
                if order.isEmpty {order=training.indices.map{($0,drand48())}.sorted{$0.1<$1.1}.map{$0.0}}
                let pick=order.removeLast(),row=training[pick]
                let (x,n)=ids(row)
                let other=row.rejected.map{side(row,$0)}
                let run=valueAndGrad(model:model){m,v in
                    guard let other else{return [loss(m,v[0],n)]}
                    let gain=score(m,v[0],n)-score(m,other.0,other.1)-before[pick]
                    return [softplus(-0.1*gain)+loss(m,v[0],n)]
                }
                optimizer.learningRate=rate*min(1,Float(step)/20)*(1-0.98*Float(step)/Float(steps))
                let (value,grads)=run(model,[x])
                optimizer.update(model:model,gradients:clipGradNorm(gradients:grads,maxNorm:1).0)
                eval(model,optimizer,value[0]);total+=value[0].item(Float.self)
                if step%25==0 || step==steps {
                    print("step",step,"loss",total/Float(step%25==0 ? 25:step%25),"seconds",Int(Date().timeIntervalSince(start)),"peak GB",Double(Memory.peakMemory)/1e9);total=0;fflush(stdout)
                }
                if step%pause==0 || step==steps {print("step",step,"holdout",check());try save("step\(step)");fflush(stdout)}
                while ProcessInfo.processInfo.thermalState.rawValue>=2 {usleep(5_000_000)}
            }
        }
    }
}
