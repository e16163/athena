import AppKit
import Foundation
import MLX
import MLXLMCommon
import MLXNN
import MLXOptimizers
import MLXVLM
import Metal
import IOKit.ps

struct Seeded: RandomNumberGenerator {
    var state:UInt64=731
    mutating func next()->UInt64 {
        state &+= 0x9e3779b97f4a7c15
        var v=state
        v=(v ^ (v>>30)) &* 0xbf58476d1ce4e5b9
        v=(v ^ (v>>27)) &* 0x94d049bb133111eb
        return v ^ (v>>31)
    }
}
struct Sample:Codable {let prompt:String,answer:String}
struct Prompt:Codable {let cat:String,accept:String,turns:[String]}
struct Answer:Codable {let cat:String,accept:String,turns:[String],answer:String,label:String,firstMS:Int,totalMS:Int}
let fm=FileManager.default
#if ROUND11
let round11=true
#else
let round11=false
#endif
#if ROUND12
let root=URL.applicationSupportDirectory.appending(path:"Night12")
#else
let root=URL.applicationSupportDirectory.appending(path:round11 ? "Night11":"Night9")
#endif
struct Trial: Codable {
    let name:String
    let rate:Float
    let training, validation:[Sample]
}
let res=Bundle.main.resourceURL!
let proc=ProcessInfo.processInfo
enum Failure:Error {case offline, interrupted, unstable, missingModel}
func log(_ line:String) {
    let path=root.appending(path:"run.log")
    guard let data="\(Date()) \(line)\n".data(using:.utf8) else{return}
    if !fm.fileExists(atPath:path.path){fm.createFile(atPath:path.path,contents:nil)}
    if let f=try? FileHandle(forWritingTo:path){_ = try? f.seekToEnd();try? f.write(contentsOf:data);try? f.close()}
}
func verifyOffline() throws {
    let fd=socket(AF_INET,SOCK_STREAM,0)
    defer{close(fd)}
    var addr=sockaddr_in()
    addr.sin_family=sa_family_t(AF_INET);addr.sin_len=UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_addr.s_addr=inet_addr("127.0.0.1");addr.sin_port=UInt16(9).bigEndian
    let code=withUnsafePointer(to:&addr){p in p.withMemoryRebound(to:sockaddr.self,capacity:1){a in
        Darwin.connect(fd,a,socklen_t(MemoryLayout<sockaddr_in>.size)) == -1 ? errno : 0
    }}
    guard code==EPERM || code==EACCES else{throw Failure.offline}
    log("App Sandbox denied socket, errno \(code). Metal: \(MTLCreateSystemDefaultDevice()?.name ?? "unavailable")")
    guard MTLCreateSystemDefaultDevice() != nil else{throw Failure.missingModel}
}
func ready() throws {
    var waiting=false
    while true {
        if fm.fileExists(atPath:root.appending(path:"STOP").path) {throw Failure.interrupted}
        let info=IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let source=IOPSGetProvidingPowerSourceType(info).takeUnretainedValue() as String
        let devices=IOPSCopyPowerSourcesList(info).takeRetainedValue() as NSArray
        var charge=0
        for item in devices {
            if let desc=IOPSGetPowerSourceDescription(info,item as CFTypeRef)?.takeUnretainedValue() as? [String:Any],
               desc["Type"] as? String == "InternalBattery",let n=desc["Current Capacity"] as? Int,let max=desc["Max Capacity"] as? Int,max>0 {
                charge=n*100/max
            }
        }
        if proc.thermalState.rawValue<2 && (source=="AC Power" || charge>=55) && !proc.isLowPowerModeEnabled {return}
        if !waiting {log("Waiting on power or heat: \(source), charge \(charge), thermal \(proc.thermalState.rawValue), low power \(proc.isLowPowerModeEnabled)");waiting=true}
        Thread.sleep(forTimeInterval:10)
    }
}
func read<T:Decodable>(_ path:String) throws -> [T] {
    try JSONDecoder().decode([T].self,from:Data(contentsOf:res.appending(path:path+".json")))
}
func train(_ trial:Trial?=nil) async throws {
    try verifyOffline()
    let seed = trial == nil ? res.appending(path:"SeedAdapter") : root.appending(path:"seed")
    let data = trial?.training
    let validation = trial?.validation
    let training:[Sample]=try data ?? read("round7"), practice:[Sample]=trial == nil ? try read("practice") : [], holdout:[Sample]=try validation ?? read("check")
    Memory.cacheLimit=700_000_000
    MLXRandom.seed(7)
    log("Loading local 4B model, \(training.count) training, \(practice.count) practice, \(holdout.count) validation")
    let container=try await VLMModelFactory.shared.loadContainer(from:res.appending(path:"TutorModel"),using:LocalVocabulary())
    try await container.perform {context in
        let model=context.model, tokenizer=context.tokenizer
        var rng=Seeded()
        func ids(_ r:Sample)->(MLXArray,Int) {
            let p=tokenizer.encode(text:r.prompt,addSpecialTokens:false),t=tokenizer.encode(text:r.answer+"<|im_end|>",addSpecialTokens:false)
            return (MLXArray((p+t).map(Int32.init)).reshaped(1,-1),p.count)
        }
        let settings=LoRAConfiguration(numLayers:16,loraParameters:.init(rank:8,scale:2,keys:["self_attn.q_proj","self_attn.v_proj","self_attn.o_proj","linear_attn.out_proj","mlp.gate_proj","mlp.up_proj","mlp.down_proj"]))
        model.freeze()
        try LoRAContainer.from(directory:seed).load(into:model)
        guard model.trainableParameters().flattened().reduce(0, { $0+$1.1.size }) == 5832704 else{throw Failure.unstable}
        log("Trainable parameters \(model.trainableParameters().flattened().reduce(0){$0+$1.1.size})")
        func loss(_ m:Module,_ x:MLXArray,_ start:Int)->MLXArray {
            let logits=(m as! any LanguageModel)(LMInput.Text(tokens:x[0...,0..<(x.dim(1)-1)]),cache:nil,state:nil).logits
            return crossEntropy(logits:logits[0...,(start-1)...].asType(.float32),targets:x[0...,start...],reduction:.mean)
        }
        func losses(_ rows:[Sample])throws->[Float] {
            model.train(false);defer{model.train()}
            return try rows.map{ r in
                try ready()
                let (x,n)=ids(r)
                let v=loss(model,x,n).item(Float.self)
                guard v.isFinite else{throw Failure.unstable}
                Memory.clearCache()
                return v
            }
        }
        func save(_ name:String)throws {
            let to=root.appending(path:name)
            try fm.createDirectory(at:to,withIntermediateDirectories:true)
            try MLX.save(arrays:Dictionary(uniqueKeysWithValues:model.trainableParameters().flattened()),url:to.appending(path:"adapters.safetensors"))
            try JSONEncoder().encode(settings).write(to:to.appending(path:"adapter_config.json"),options:.atomic)
        }
        func fit(_ set:[Sample],_ name:String,_ rate:Float)throws {
            let optimizer=AdamW(learningRate:rate,weightDecay:0.01)
            var total:Float=0
            let order=set.shuffled(using:&rng)
            model.train()
            for (i,r) in order.enumerated(){
                try ready()
                let (x,n)=ids(r)
                guard x.dim(1)<1024 else{throw Failure.unstable}
                let run=valueAndGrad(model:model){m,v in [loss(m,v[0],n)]}
                optimizer.learningRate=rate*min(1,Float(i+1)/40)*(1-0.97*Float(i)/Float(set.count))
                let (value,grads)=run(model,[x])
                optimizer.update(model:model,gradients:clipGradNorm(gradients:grads,maxNorm:1).0)
                eval(model,optimizer,value[0]);total+=value[0].item(Float.self)
                guard total.isFinite, Memory.peakMemory<9_000_000_000 else{throw Failure.unstable}
                if (i+1)%50==0 || i==0 || i+1==set.count {
                    log("\(name) step \(i+1)/\(set.count), loss \(total/Float(i+1)), peak \(Memory.peakMemory)")
                }
                if (i+1)%500==0 {try save("\(name)-partial-\(i+1)")}
            }
            try save(name)
            let v=try losses(holdout)
            log("\(name) validation loss \(v.reduce(0,+)/Float(v.count))")
        }
        let start=try losses(holdout)
        log("Initial validation loss \(start.reduce(0,+)/Float(start.count))")
        if let trial {
            try fit(training,trial.name,trial.rate)
            return
        }
        if round11 {
            try fit(training,"r11",0.000009)
            return
        }
        try fit(training,"r9",0.000015)
        let errors=try losses(practice)
        try JSONEncoder().encode(errors).write(to:root.appending(path:"difficulty.json"),options:.atomic)
        let hard=errors.indices.sorted{errors[$0]>errors[$1]}.prefix(140).map{practice[$0]}
        let replay=Array(training.shuffled(using:&rng).prefix(290))
        try fit(hard+replay,"r10",0.000008)
        let after=try losses(practice)
        log("Practice before/after \(errors.reduce(0,+)/Float(errors.count)) / \(after.reduce(0,+)/Float(after.count))")
    }
}
@MainActor func test(_ name:String) async throws {
    try verifyOffline()
    let dir=root.appending(path:name)
    try fm.createDirectory(at:dir,withIntermediateDirectories:true)
    let scratch=URL.temporaryDirectory.appending(path:UUID().uuidString)
    defer{try? fm.removeItem(at:scratch)}
    LocalTutor.nightAdapter=name=="b16" ? nil : dir
    Lesson.usePlanner("Tutor")
    let store=Store(directory:scratch)
    store.allowModelFallback=false
    defer{store.tutor.unload()}
    try ready()
    await store.tutor.warmUp()
    for set in "chat general open transfer reA hardA skA skB dev sealed sealed2 sealed3 sealed4 sealed5 sealed6 sealed7 sealed8".split(separator:" ") {
        let cases:[Prompt]=try read("inputs/"+String(set))
        var rows=[Answer]()
        let out=dir.appending(path:String(set)+".json")
        for c in cases {
            store.new()
            var ms=0
            for q in c.turns {
                try ready()
                store.draft=q
                let start=proc.systemUptime
                store.send()
                await store.task?.value
                ms=Int((proc.systemUptime-start)*1000)
            }
            guard let t=store.current?.turns.last,!t.user else{throw Failure.missingModel}
            rows.append(Answer(cat:c.cat,accept:c.accept,turns:c.turns,answer:t.text,label:t.label,firstMS:store.firstTextMS ?? 0,totalMS:ms))
            try JSONEncoder().encode(rows).write(to:out,options:.atomic)
        }
        log("\(name) \(set) \(rows.count) responses")
    }
}
@main struct Night {
    @MainActor static func main(){
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                try fm.createDirectory(at:root,withIntermediateDirectories:true)
                try verifyOffline()
                #if !ROUND12
                log(round11 ? "Preparing offline continuation from Round 6":"Preparing offline continuation from Round 7")
                #endif
                let activity=proc.beginActivity(options:[.idleSystemSleepDisabled,.automaticTerminationDisabled],reason:"Athena offline training and regression checks")
                defer{proc.endActivity(activity)}
                try await Task.sleep(for:.seconds(2))
                log("Checking resources")
                try ready()
                #if ROUND12
                for index in 0..<12 {
                    let file=root.appending(path:"trial-\(index).json")
                    log("Awaiting trial \(index)")
                    let deadline=proc.systemUptime+900
                    while !fm.fileExists(atPath:file.path) {
                        try ready()
                        if proc.systemUptime>deadline {throw Failure.interrupted}
                        try await Task.sleep(for:.seconds(3))
                    }
                    let trial=try JSONDecoder().decode(Trial.self,from:Data(contentsOf:file))
                    if trial.name=="done" {break}
                    guard trial.name.range(of:"^r[0-9]+[a-z]*$",options:.regularExpression) != nil,
                          (0...0.00002).contains(trial.rate) else {throw Failure.unstable}
                    let dir=root.appending(path:trial.name)
                    guard !fm.fileExists(atPath:dir.path) else {throw Failure.unstable}
                    if trial.training.isEmpty {
                        try fm.copyItem(at:root.appending(path:"seed"),to:dir)
                    } else {
                        guard !trial.validation.isEmpty else {throw Failure.unstable}
                        try await train(trial)
                    }
                    Memory.clearCache()
                    try await test(trial.name)
                    Memory.clearCache()
                    log("Completed \(trial.name)")
                }
                #else
                log("Loading examples")
                if !fm.fileExists(atPath:root.appending(path:round11 ? "r11/adapter_config.json":"r10/adapter_config.json").path){try await train()}
                log("Ready for evaluation")
                while !round11 && !fm.fileExists(atPath:root.appending(path:"Evaluate").path) {
                    try ready()
                    try await Task.sleep(for:.seconds(5))
                }
                Memory.clearCache()
                for n in (round11 ? ["r11"]:["r9","r10"]) {try await test(n);Memory.clearCache()}
                #endif
                log("Finished")
            } catch {log("Stopped: \(error)")}
            app.terminate(nil)
        }
        app.run()
    }
}
