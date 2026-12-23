// Developer-only. LoRA training for the bundled Qwen3.5 model, fully offline.
// usage: Train <model dir> <train.json> <valid.json> <out dir> <steps> <layers> <rank> <rate>
// Rows are {"prompt": text ending where the reply begins, "answer": reply}. Only the reply is learned.
import Foundation
import MLX
import MLXLMCommon
import MLXNN
import MLXOptimizers
import MLXVLM

struct Row:Codable {let prompt:String,answer:String}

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
            _=try LoRAContainer.from(model:model,configuration:settings)
            print("trainable values",model.trainableParameters().flattened().reduce(0){$0+$1.1.size})
            func loss(_ m:Module,_ x:MLXArray,_ start:Int)->MLXArray {
                let logits=(m as! any LanguageModel)(LMInput.Text(tokens:x[0...,0..<(x.dim(1)-1)]),cache:nil,state:nil).logits
                return crossEntropy(logits:logits[0...,(start-1)...].asType(.float32),targets:x[0...,start...],reduction:.mean)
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
            print("step 0 holdout",check())
            var order=[Int](),total:Float=0,start=Date()
            model.train()
            for step in 1...steps {
                if order.isEmpty {order=Array(training.indices).shuffled()}
                let (x,n)=ids(training[order.removeLast()])
                let run=valueAndGrad(model:model){m,v in [loss(m,v[0],n)]}
                optimizer.learningRate=rate*min(1,Float(step)/20)*(1-0.98*Float(step)/Float(steps))
                let (value,grads)=run(model,[x])
                optimizer.update(model:model,gradients:clipGradNorm(gradients:grads,maxNorm:1).0)
                eval(model,optimizer,value[0]);total+=value[0].item(Float.self)
                if step%25==0 || step==steps {
                    print("step",step,"loss",total/Float(step%25==0 ? 25:step%25),"seconds",Int(Date().timeIntervalSince(start)),"peak GB",Double(Memory.peakMemory)/1e9);total=0;fflush(stdout)
                }
                if step%200==0 || step==steps {print("step",step,"holdout",check());try save("step\(step)");fflush(stdout)}
                while ProcessInfo.processInfo.thermalState.rawValue>=2 {usleep(5_000_000)}
            }
        }
    }
}
