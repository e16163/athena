// Developer-only. Reinforcement learning on this Mac: several answers to one question, +1 right, 0 "not sure", -1 made up
// (TruthRL, arXiv 2509.25760), each compared with the average of its group (GRPO).
// Reinforce learn <model dir> <seed adapter dir> <rows.json> <out dir> <rate> <minutes>
// Reinforce test  <model dir> <adapter dir>      <rows.json> <out.json>
// Rows are {"prompt","gold"}. The prompt is the finished text the app would send.
import Foundation
import MLX
import MLXLMCommon
import MLXNN
import MLXOptimizers
import MLXVLM

struct Item:Codable {let prompt:String,gold:[String]}
let group=4,longest=48

@main struct Reinforce {
    static func cool() {while ProcessInfo.processInfo.thermalState.rawValue>=2 {usleep(5_000_000)}}
    static func plain(_ s:String)->String {
        " "+s.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:Locale(identifier:"en_US")).lowercased().split{!$0.isLetter && !$0.isNumber}.filter{!["the","a","an"].contains($0)}.joined(separator:" ")+" "
    }
    static func reward(_ answer:String,_ gold:[String])->Float {
        let a=plain(answer)
        if gold.contains(where:{let g=plain($0);return g.count>2 && a.contains(g)}) {return 1}
        return answer.range(of:#"(?i)not (?:sure|certain)|n['’]t (?:know|have)|do(?:es)? not (?:know|say|state|mention|contain|specify)"#,options:.regularExpression) != nil ? 0:-1
    }
    static func write(_ context:ModelContext,_ p:[Int],heat:Float) throws->(text:String,tokens:[Int]) {
        var out=[Int](),text=""
        let stop=Set([context.tokenizer.convertTokenToId("<|im_end|>"),context.tokenizer.eosTokenId].compactMap{$0})
        var turn=try TokenIterator(prompt:MLXArray(p.map(Int32.init)),model:context.model,parameters:GenerateParameters(maxTokens:longest,temperature:heat,topP:heat==0 ? 1:0.95))
        while let t=turn.next() {
            if stop.contains(t) {out.append(t);break}
            out.append(t)
            // One sentence is what gets marked.
            text=context.tokenizer.decode(tokenIds:out)
            if out.count>6,text.hasSuffix(".") || text.contains("\n") {break}
        }
        return (text,out)
    }
    static func main() async throws {
        let a=CommandLine.arguments,seed=URL(fileURLWithPath:a[3])
        Memory.cacheLimit=500_000_000
        let rows=try JSONDecoder().decode([Item].self,from:Data(contentsOf:URL(fileURLWithPath:a[4])))
        let settings=try JSONDecoder().decode(LoRAConfiguration.self,from:Data(contentsOf:seed.appending(path:"adapter_config.json")))
        let container=try await VLMModelFactory.shared.loadContainer(from:URL(fileURLWithPath:a[2]),using:LocalVocabulary())
        try await container.perform{context in
            try adapt(context.model,settings,seed:seed)
            if a[1]=="test" {
                var right=0,none=0,wrong=0,told=[[String:String]]()
                for r in rows {
                    cool()
                    let p=context.tokenizer.encode(text:r.prompt,addSpecialTokens:false),x=try write(context,p,heat:0),s=reward(x.text,r.gold)
                    if s>0 {right+=1} else if s==0 {none+=1} else {wrong+=1}
                    told.append(["a":x.text,"s":"\(Int(s))","g":r.gold.joined(separator:"|")])
                    Memory.clearCache()
                }
                try JSONEncoder().encode(told).write(to:URL(fileURLWithPath:a[5]))
                print("right",right,"not sure",none,"made up",wrong);return
            }
            try learn(context,settings,rows,URL(fileURLWithPath:a[5],isDirectory:true),Float(a[6])!,Double(a[7])!*60)
        }
    }
    static func learn(_ context:ModelContext,_ settings:LoRAConfiguration,_ rows:[Item],_ out:URL,_ rate:Float,_ seconds:Double) throws {
        let model=context.model,began=Date(),optimizer=AdamW(learningRate:rate,weightDecay:0)
        func save(_ name:String) throws {
            let to=out.appending(path:name);try FileManager.default.createDirectory(at:to,withIntermediateDirectories:true)
            try MLX.save(arrays:Dictionary(uniqueKeysWithValues:model.trainableParameters().flattened()),url:to.appending(path:"adapters.safetensors"))
            try JSONEncoder().encode(settings).write(to:to.appending(path:"adapter_config.json"))
        }
        func chance(_ m:Module,_ x:MLXArray,_ start:Int)->MLXArray {
            let logits=(m as! any LanguageModel)(LMInput.Text(tokens:x[0...,0..<(x.dim(1)-1)]),cache:nil,state:nil).logits
            return takeAlong(logSoftmax(logits[0,(start-1)...].asType(.float32),axis:-1),x[0,start...].expandedDimensions(axis:-1),axis:-1).mean()
        }
        var seen=0,used=0,tally:[Float:Int]=[:]
        outer:for round in 0..<9 {
            for r in rows.shuffled() {
                if Date().timeIntervalSince(began)>seconds {break outer}
                cool()
                let p=context.tokenizer.encode(text:r.prompt,addSpecialTokens:false)
                model.train(false)
                let all=try (0..<group).map{_ in try write(context,p,heat:1)}
                let marks=all.map{reward($0.text,r.gold)},mean=marks.reduce(0,+)/Float(group)
                seen+=1;for m in marks {tally[m,default:0]+=1}
                // Nothing to learn from four answers that are equally good or bad.
                let spread=sqrt(marks.reduce(0){$0+($1-mean)*($1-mean)}/Float(group))
                if spread>0 {
                    var sum:ModuleParameters?
                    model.train()
                    for (x,mark) in zip(all,marks) where mark != mean && !x.tokens.isEmpty {
                        let pull=(mark-mean)/spread/Float(group)
                        let run=valueAndGrad(model:model){m,v in [-pull*chance(m,v[0],p.count)]}
                        let (_,g)=run(model,[MLXArray((p+x.tokens).map(Int32.init)).reshaped(1,-1)])
                        sum=sum.map{$0.mapValues(g){a,b in b.map{a+$0} ?? a}} ?? g
                        eval(sum!);Memory.clearCache()
                    }
                    optimizer.learningRate=rate*min(1,Float(used+1)/10)
                    optimizer.update(model:model,gradients:clipGradNorm(gradients:sum!,maxNorm:0.5).0)
                    eval(model,optimizer);used+=1
                    if used%60==0 {try save("step\(used)")}
                }
                Memory.clearCache()
                if seen%20==0 {print("round",round,"questions",seen,"updates",used,"right",tally[1] ?? 0,"not sure",tally[0] ?? 0,"made up",tally[-1] ?? 0,"seconds",Int(Date().timeIntervalSince(began)),"peak GB",Double(Memory.peakMemory)/1e9);tally=[:];fflush(stdout)}
            }
        }
        try save("final")
    }
}
