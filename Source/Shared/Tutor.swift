import Foundation
import JavaScriptCore
import CoreImage
import ImageIO
import Vision
#if canImport(MLXVLM)
import MLXVLM
import MLX
#if os(iOS) || MAPPED
import MLXNN
#endif
#if os(iOS)
import UIKit
#endif
import Metal
import MLXLMCommon
import Tokenizers
import os

// Only load tokenizers from the same local folder as the bundled weights.
struct LocalVocabulary:MLXLMCommon.TokenizerLoader {
    func load(from directory:URL) async throws -> any MLXLMCommon.Tokenizer {
        // The speed helper uses the model's own words, so the app carries one copy of them.
        let own=FileManager.default.fileExists(atPath:directory.appending(path:"tokenizer.json").path)
        let tokens=try await Tokenizers.AutoTokenizer.from(modelFolder:own ? directory:directory.deletingLastPathComponent().appending(path:"TutorModel"))
        return Vocabulary(tokens:tokens)
    }
    private struct Vocabulary:MLXLMCommon.Tokenizer {
        let tokens:any Tokenizers.Tokenizer
        var bosToken:String? {tokens.bosToken}
        var eosToken:String? {tokens.eosToken}
        var unknownToken:String? {tokens.unknownToken}
        func convertTokenToId(_ token:String)->Int? {tokens.convertTokenToId(token)}
        func convertIdToToken(_ id:Int)->String? {tokens.convertIdToToken(id)}
        func encode(text:String,addSpecialTokens:Bool)->[Int] {
            tokens.encode(text:text,addSpecialTokens:addSpecialTokens)
        }
        func decode(tokenIds:[Int],skipSpecialTokens:Bool)->String {
            tokens.decode(tokens:tokenIds,skipSpecialTokens:skipSpecialTokens)
        }
        func applyChatTemplate(messages:[[String:any Sendable]],tools:[[String:any Sendable]]?,additionalContext:[String:any Sendable]?)throws->[Int] {
            try tokens.applyChatTemplate(messages:messages,tools:tools,additionalContext:additionalContext)
        }
    }
}
#if os(iOS) || MAPPED
// iOS closes an app that holds too much memory, but file pages do not count: it can drop them and
// read them again. So point the model at its weights in the app bundle instead of copying 2.4 GB in.
func mappedModel(from folder:URL,roomy:Bool) async throws -> ModelContainer {
    struct Tensor:Decodable {let dtype:String,shape:[Int],data_offsets:[Int]}
    enum Entry:Decodable {
        case tensor(Tensor),other
        init(from decoder:any Swift.Decoder){self=(try? Tensor(from:decoder)).map{.tensor($0)} ?? .other}
    }
    let types:[String:DType]=["BF16":.bfloat16,"F16":.float16,"F32":.float32,"U32":.uint32]
    let file=try Data(contentsOf:folder.appending(path:"model.safetensors"),options:.alwaysMapped) as NSData
    guard file.length>8 else{throw LocalIssue.missingQwen}
    let header=Int(file.bytes.loadUnaligned(as:UInt64.self))
    guard header>0,header<file.length-8 else{throw LocalIssue.missingQwen}
    let entries=try JSONDecoder().decode([String:Entry].self,from:file.subdata(with:NSRange(location:8,length:header)))
    let start=UnsafeMutableRawPointer(mutating:file.bytes),page=Int(getpagesize())
    var weights=[String:MLXArray]()
    for (name,entry) in entries {
        guard case .tensor(let t)=entry else{continue}
        let from=8+header+t.data_offsets[0],size=t.data_offsets[1]-t.data_offsets[0]
        guard let type=types[t.dtype],size>0,from+size<=file.length,size==t.shape.reduce(type.size,*) else{throw LocalIssue.missingQwen}
        if size<page {
            weights[name]=MLXArray(Data(bytes:start+from,count:size),t.shape,dtype:type)
            continue
        }
        // Metal can only borrow whole pages, so borrow the pages around the tensor and slice it out.
        // stage_combo.sh pads the file so every tensor starts on a multiple of its element size.
        let lead=from%page,count=size/type.size
        guard lead%type.size==0 else{throw LocalIssue.missingQwen}
        let span=(lead+size+page-1)/page*page
        let pages=MLXArray(rawPointer:start+from-lead,[span/type.size],dtype:type){withExtendedLifetime(file){}}
        weights[name]=pages[(lead/type.size)..<(lead/type.size+count)].reshaped(t.shape)
    }
    let settings=try Data(contentsOf:folder.appending(path:"config.json"))
    let base=try JSONDecoder().decode(BaseConfiguration.self,from:settings)
    let model=try Qwen35(JSONDecoder().decode(Qwen35Configuration.self,from:settings))
    weights=try model.sanitize(weights:weights,metadata:["format":"mlx"])
    quantize(model:model){path,_ in
        weights[path+".scales"]==nil ? nil : base.perLayerQuantization?.quantization(layer:path)?.asTuple
    }
    try model.update(parameters:ModuleParameters.unflattened(weights),verify:[.all])
    // Copies 430 MB so that answers match the standard loader word for word. Skip it when short of room.
    if roomy {try model.prepare()}
    eval(model)
    let words=try await LocalVocabulary().load(from:folder)
    let processor=try Qwen3VLProcessor(JSONDecoder().decode(Qwen3VLProcessorConfiguration.self,
        from:Data(contentsOf:folder.appending(path:"preprocessor_config.json"))),tokenizer:words)
    return ModelContainer(context:ModelContext(
        configuration:ModelConfiguration(directory:folder,eosTokenIds:base.effectiveEOSTokenIds,reasoningConfig:model.reasoningConfig),
        model:model,processor:processor,tokenizer:words))
}
#endif
#endif

struct Lesson {
    let calculation: (kind:String,text:String)?
    let compact:Bool
    // A hard problem: worked out in full, with no lookup and no trimming afterwards.
    let worked:Bool
    // The message answers Athena's study question, so "1/2" is marked and not calculated.
    let answering:Bool
    // Athena's own question, to be answered before she sees the user's answer. Otherwise she tends to agree with it.
    let check:String
    let rules:String
    let prompt:String
    let fallback:String
    let current:String
    @MainActor private static let planner:JSValue? = {
        let js=JSContext()
        if let url=Bundle.main.url(forResource:"Tutor",withExtension:"js"),let source=try? String(contentsOf:url,encoding:.utf8){
            js?.evaluateScript(source)
        }
        return js?.objectForKeyedSubscript("planTurn")
    }()
    // Points for a graph of y in x, or nil when the formula is not one the app can draw.
    @MainActor static func curve(_ formula:String)->String? {
        guard let points=planner?.context.objectForKeyedSubscript("curve").call(withArguments:[formula]),points.isString else{return nil}
        return points.toString()
    }
    @MainActor init(_ question:String,_ turns:[Turn],verdict:(answer:String,correct:Bool)?=nil){
        let history=turns.enumerated().map{ index,turn in
            index < turns.count-6 ? (turn.user ? String(turn.text.prefix(320)) : "") : String(turn.text.suffix(1100))
        }
        let result=Self.planner?.call(withArguments:[question,history,LocalTutor.helperFolder != nil]+(verdict.map{[["answer":$0.answer,"correct":$0.correct]]} ?? []))?.toDictionary()
        if let tool=result?["tool"] as? [String:String],let kind=tool["kind"],let text=tool["text"] {
            calculation=(kind,text)
        } else if let country=Reference.shared.reverseCapital(question) {
            calculation=(country.source,country.title)
        } else {calculation=nil}
        compact=result?["compact"] as? Bool ?? false
        worked=result?["worked"] as? Bool ?? false
        answering=result?["answering"] as? Bool ?? false
        check=result?["check"] as? String ?? ""
        rules=result?["rules"] as? String ?? "Teach directly. Work through examples and explain why each step works."
        prompt=result?["prompt"] as? String ?? question
        current=result?["current"] as? String ?? question
        fallback=result?["fallback"] as? String ?? ""
    }
}

enum LocalIssue:LocalizedError {
    case graphics, memory, missingQwen, unavailable, picture, heat, empty
    var errorDescription:String? {
        switch self {
        case .graphics:return "Aether needs this device’s graphics chip, which isn’t available right now."
        case .memory:return "There isn’t enough free memory to run Aether. Close other apps, then ask again."
        case .missingQwen:return "Some of Aether’s files are missing. Reinstall Athena, or switch to Apple."
        case .unavailable:return "Apple’s model isn’t available. Check that Apple Intelligence is on and has finished downloading."
        case .picture:return "Athena couldn’t read that picture. Try a clearer one, or switch to Aether."
        case .heat:return "Your device is too warm. Let it cool down, then ask again."
        case .empty:return "Athena didn’t get an answer. Try asking again."
        }
    }
}

func smallImage(_ bytes:Data)throws->Data {
    guard bytes.count<=32_000_000,
          let source=CGImageSourceCreateWithData(bytes as CFData,nil),
          let thumbnail=CGImageSourceCreateThumbnailAtIndex(source,0,[
            kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,
            kCGImageSourceThumbnailMaxPixelSize:1024] as CFDictionary)
    else {throw CocoaError(.fileReadCorruptFile)}
    let output=NSMutableData()
    guard let destination=CGImageDestinationCreateWithData(output as CFMutableData,"public.jpeg" as CFString,1,nil) else {throw CocoaError(.fileWriteUnknown)}
    CGImageDestinationAddImage(destination,thumbnail,nil)
    guard CGImageDestinationFinalize(destination) else {throw CocoaError(.fileWriteUnknown)}
    return output as Data
}

func readPicture(_ bytes:Data)throws->String {
    let request=VNRecognizeTextRequest()
    request.automaticallyDetectsLanguage=true
    try VNImageRequestHandler(data:bytes,options:[:]).perform([request])
    let text=(request.results ?? []).compactMap{$0.topCandidates(1).first?.string}.joined(separator:"\n")
    guard !text.isEmpty else {throw LocalIssue.picture}
    return String(text.prefix(1500))
}

#if os(iOS)
// Cancel only the MLX worker on pressure. The caller can still use the offline fallback.
@MainActor final class PhoneInference {
    private var worker:Task<Void,Error>?
    private var interrupted=false

    func interrupt(){
        interrupted=true
        worker?.cancel()
    }

    func run(_ body:@escaping @MainActor () async throws -> Void,
             drain:() async -> Void) async throws {
        try Task.checkCancellation()
        precondition(worker==nil)
        interrupted=false
        let task=Task { @MainActor in
            try Task.checkCancellation()
            try await body()
        }
        worker=task
        defer {worker=nil}
        let result=await withTaskCancellationHandler {
            await task.result
        } onCancel: {
            task.cancel()
        }
        await drain()
        try Task.checkCancellation()
        if interrupted {throw LocalIssue.memory}
        try result.get()
    }
}
#endif

@MainActor final class LocalTutor {
    // The helper marks the 4B model on both platforms.
    nonisolated static let helperFolder:URL? = Bundle.main.url(forResource:"TutorHelper",withExtension:nil)
    // Characters of conversation kept in the model. The phone model has far less memory to spend.
    #if os(iOS)
    nonisolated static let memory=helperFolder==nil ? 4800 : 8000
    #else
    nonisolated static let memory=helperFolder==nil ? 4800 : 24000
    #endif
    private(set) var reusedSession=false
    #if canImport(MLXVLM)
    private var container:ModelContainer?
    // Optional helper that guesses the next words for the main model to check, for speed.
    private var helper:MTPDrafterContainer?
    private struct Cache {
        let session:ChatSession
        let lastReply:UUID
        let instructions:String
        let compact:Bool
        let characters:Int
        let helped:Bool
    }
    private var cache:Cache?
    // The checks give the same long instructions every time. They are read once, and each check starts from a copy.
    private final class Primed:@unchecked Sendable {
        let cache:[any KVCache],state:LMOutput.State?
        init(_ cache:[any KVCache],_ state:LMOutput.State?){self.cache=cache;self.state=state}
    }
    private static let fixed:Set<String>=[Store.rewriting]
    #if os(iOS) || MAPPED
    private static let step=128
    #else
    private static let step:Int?=nil
    #endif
    private var primed=[String:Primed](),lent=[String]()
    private func prime(_ rules:String,_ container:ModelContainer) async throws->Primed? {
        if let ready=primed[rules] {return ready}
        // Page lines are read once and shared by every check of one answer. An answer goes back and forth between two sets, so the newest two are kept.
        while lent.count>1 {primed[lent.removeFirst()]=nil}
        if rules.hasPrefix(Store.shown) {lent.append(rules)}
        let made=try await container.perform {context->Primed? in
            // The template needs a question, so one is added and then cut off again where the user's turn starts.
            let input=try await context.processor.prepare(input:UserInput(chat:[.system(rules),.user("x")],additionalContext:["enable_thinking":false]))
            let all=input.text.tokens.reshaped([-1]).asArray(Int.self)
            guard let mark=context.tokenizer.convertTokenToId("<|im_start|>"),let cut=all.indices.filter({all[$0]==mark}).dropFirst().first else{return nil}
            let cache=try context.model.newCache(parameters:nil)
            guard case .logits(let out)=try context.model.prepare(LMInput(tokens:MLXArray(all[..<cut].map(Int32.init))[.newAxis]),cache:cache,state:nil,windowSize:Self.step) else{return nil}
            // Only what was read is kept, so the guess at the next word is never worked out.
            eval(cache)
            return Primed(cache,out.state)
        }
        primed[rules]=made
        return made
    }
    private lazy var folder:URL? = {
        let candidates=[Bundle.main.resourceURL?.appending(path:"TutorModel")].compactMap{$0}
        return candidates.first{url in
            ["config.json","tokenizer.json","model.safetensors"].allSatisfy{
                FileManager.default.fileExists(atPath:url.appending(path:$0).path)
            }
        }
    }()
    var installed:Bool {folder != nil}
    private var pending:Task<ModelContainer,Error>?
    private var generation=0
    #if os(iOS)
    private let inference=PhoneInference()
    private var leftApp=false
    private var shortOfMemory=false
    init(){
        NotificationCenter.default.addObserver(forName:UIApplication.didEnterBackgroundNotification,object:nil,queue:.main){[weak self] _ in
            MainActor.assumeIsolated {
                self?.leftApp=true
                Meaning.resting=true
                self?.inference.interrupt()
            }
        }
        NotificationCenter.default.addObserver(forName:UIApplication.willEnterForegroundNotification,object:nil,queue:.main){_ in Meaning.resting=false}
    }
    #endif
    func unload(){
        #if os(iOS)
        inference.interrupt()
        #endif
        generation += 1
        pending?.cancel()
        pending=nil
        cache=nil
        primed=[:];lent=[]
        container=nil
        helper=nil
        #if os(iOS) && !targetEnvironment(simulator)
        MLX.Memory.clearCache()
        #endif
    }
    // Typing and Send share the same load, even when Send arrives mid-load.
    func warmUp() async {
        guard container==nil,pending==nil,
              !ProcessInfo.processInfo.isLowPowerModeEnabled,
              ProcessInfo.processInfo.thermalState.rawValue<2 else{return} // a slightly warm phone still loads it when asked
        #if os(iOS)
        // The first pass reads the weights from storage and builds the graphics code. Do it before the first message.
        // generate() also loads the model, and survives the app being left while it loads.
        try? await generate("Hi",rules:"",prior:[],replyID:UUID(),allowReuse:false,image:nil,compact:true,limit:1){_ in}
        #else
        _=try? await prepare()
        #endif
    }
    var ready:Bool {container != nil}
    // Names a chat without losing the session that the next message continues.
    /// What the model knows by heart. Asked for a trivia fact from memory it was right 16 times in 280, and for textbook knowledge 49 times in 53,
    /// when it called the question textbook knowledge and was sure of every word that was not in the question. Anything else gives nil.
    func knows(_ q:String,above:Float = -0.5) async throws->String? {
        #if targetEnvironment(simulator)
        return nil
        #else
        try Task.checkCancellation()
        let container=try await prepare()
        #if os(iOS)
        // The graphics chip may not be used in the background, and a phone short of memory goes without.
        guard UIApplication.shared.applicationState != .background,os_proc_available_memory()>500_000_000 else{return nil}
        defer {MLX.Memory.clearCache()}
        var known:String?
        do {try await inference.run({known=try await withError {try await self.recite(q,above,container)}},drain:{})} catch {try Task.checkCancellation()}
        return known
        #else
        return try await recite(q,above,container)
        #endif
        #endif
    }
    private func recite(_ q:String,_ above:Float,_ container:ModelContainer) async throws->String? {
        try await container.perform {context->String? in
            let end="<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n",tk=context.tokenizer
            guard let model=context.model as? any LanguageModel else{return nil}
            func read(_ ids:[Int])->MLXArray {model(LMInput.Text(tokens:MLXArray(ids.map(Int32.init)).reshaped(1,-1)),cache:nil,state:nil).logits[0]}
            let sort=tk.encode(text:"<|im_start|>system\nYou sort questions. Reply only Yes or No.<|im_end|>\n<|im_start|>user\nQuestion: \(q)\n\nIs this about a general idea, rule, tool or method in a technical subject, rather than about one particular person, place, event, company or work? Reply Yes or No."+end,addSpecialTokens:false)
            let odds=softmax(read(sort)[sort.count-1].asType(.float32),axis:-1)
            func chance(_ w:[String])->Float {w.compactMap{tk.convertTokenToId($0)}.map{odds[$0].item(Float.self)}.reduce(0,+)}
            let yes=chance(["Yes","yes"," Yes"]),no=chance(["No","no"," No"])
            guard yes>=0.8*(yes+no) else{return nil}
            let ask=tk.encode(text:"<|im_start|>system\nYou are Athena, a friendly assistant. Answer accurately in a few plain sentences. For math or logic, reason briefly first, then give the answer. If a needed fact was not given, say what is missing. If you do not know, say so.<|im_end|>\n<|im_start|>user\n\(q)\nAnswer in one short sentence with only the answer, no extra details."+end,addSpecialTokens:false)
            let said:GenerateResult=try MLXLMCommon.generate(input:LMInput(tokens:MLXArray(ask.map(Int32.init))),parameters:GenerateParameters(maxTokens:70,temperature:0),context:context){(_:[Int]) in .more}
            let ids=tk.encode(text:said.output,addSpecialTokens:false)
            guard !ids.isEmpty,ids.count<70 else{return nil}
            let start=ask.count-1,seen=read(ask+ids)[start..<(start+ids.count)].asType(.float32)
            let sure=log(softmax(seen,axis:-1))
            let each=takeAlong(sure,MLXArray(ids.map(Int32.init)).reshaped(-1,1),axis:-1).reshaped(-1).asArray(Float.self)
            let asked=Set(tokens(q))
            for (id,p) in zip(ids,each) where p < above {
                let w=tk.decode(tokenIds:[id],skipSpecialTokens:false).trimmingCharacters(in:.whitespaces).lowercased()
                if !w.isEmpty,!asked.contains(w) {return nil}
            }
            return said.output.trimmingCharacters(in:.whitespacesAndNewlines)
        }
    }
    func title(_ turns:[Turn]) async -> String? {
        let kept=cache,version=generation
        defer {if version==generation,container != nil {cache=kept}}
        var name=""
        let talk=turns.prefix(4).map{($0.user ? "User: ":"Assistant: ")+String($0.text.prefix(300))}.joined(separator:"\n")
        do {
            try await generate("Conversation:\n"+talk+"\n\nWrite a title of 2 to 5 words for the topic of this conversation. Reply with only the title.",
                rules:"You name conversations.",prior:[],replyID:UUID(),allowReuse:false,image:nil,compact:true,limit:16){name=$0}
        } catch {return nil}
        return Chat.clean(name) ?? String((turns.first?.text ?? "Chat").prefix(48))
    }
    private func prepare() async throws -> ModelContainer {
        guard let folder else{throw LocalIssue.missingQwen}
        guard ProcessInfo.processInfo.thermalState.rawValue<2 else{throw LocalIssue.heat}
        if let container {return container}
        let version=generation
        if pending==nil {
            guard MTLCreateSystemDefaultDevice() != nil else{throw LocalIssue.graphics}
            #if os(iOS)
            MLX.Memory.cacheLimit=32*1024*1024
            MLX.Memory.clearCache()
            guard os_proc_available_memory()>900_000_000 else{throw LocalIssue.memory}
            #else
            guard ProcessInfo.processInfo.physicalMemory>=8_000_000_000 else{throw LocalIssue.memory}
            #endif
            #if os(iOS)
            // The free-memory figure covers this app's limit, not the whole phone. Phones under 8 GB also
            // need space for the file pages in use, so they skip the extra copy and the speed helper.
            let roomy = !shortOfMemory && ProcessInfo.processInfo.physicalMemory>7_000_000_000 && os_proc_available_memory()>1_700_000_000
            #elseif MAPPED
            let roomy=ProcessInfo.processInfo.environment["TIGHT"]==nil
            #else
            let roomy=true
            #endif
            // Warm-up and Send must share adapter installation as well as base loading.
            pending=Task {
                #if os(iOS) || MAPPED
                let loaded=try await mappedModel(from:folder,roomy:roomy)
                #else
                let loaded=try await VLMModelFactory.shared.loadContainer(from:folder,using:LocalVocabulary())
                #endif
                try Task.checkCancellation()
                let adapter=Bundle.main.url(forResource:"TutorAdapter",withExtension:nil)
                #if os(iOS)
                if Self.helperFolder != nil && adapter == nil {throw LocalIssue.missingQwen}
                #endif
                if let url=adapter {
                    try await loaded.perform{try LoRAContainer.from(directory:url).load(into:$0.model)}
                }
                try Task.checkCancellation()
                if roomy,let url=Self.helperFolder {
                    await Qwen35VLMMTPRegistration.register()
                    let draft=try? await MTPDrafterModelFactory.visionLanguage.loadContainer(from:url,using:LocalVocabulary())
                    try Task.checkCancellation()
                    self.helper=draft
                }
                return loaded
            }
        }
        guard let pending else{throw LocalIssue.missingQwen}
        defer {if version==generation {self.pending=nil}}
        let loaded:ModelContainer
        do {loaded=try await pending.value}
        catch {
            try Task.checkCancellation()
            if version != generation {throw LocalIssue.memory}
            throw error
        }
        guard version==generation else{throw LocalIssue.memory}
        container=loaded
        return loaded
    }
    // iOS refuses graphics work once the app is in the background, so answer again on return.
    // If memory runs out, answer again in the smallest setup before giving up.
    nonisolated static var room:Int {helperFolder==nil ? 1024 : 4096}
    func generate(_ prompt:String,rules:String,prior:[Turn],replyID:UUID,allowReuse:Bool,keep:Bool=true,image:Data?,compact:Bool=false,varied:Bool=false,limit:Int=LocalTutor.room,emit:@escaping (String)->Void)async throws {
        #if targetEnvironment(simulator)
        // MLX stops the app in the simulator, which has no Apple graphics chip.
        throw LocalIssue.graphics
        #elseif os(iOS)
        while true {
            while UIApplication.shared.applicationState == .background {try await Task.sleep(for:.milliseconds(300))}
            leftApp=false
            do {
                return try await withError {
                    try await reply(prompt,rules:rules,prior:prior,replyID:replyID,allowReuse:allowReuse,keep:keep,image:image,compact:compact,varied:varied,limit:limit,emit:emit)
                }
            } catch {
                try Task.checkCancellation()
                let memory=error is MLXError || (error as? LocalIssue) == .memory
                guard leftApp || memory else{throw error}
                unload()
                if leftApp {continue}
                if shortOfMemory {throw LocalIssue.memory}
                shortOfMemory=true
            }
        }
        #else
        try await reply(prompt,rules:rules,prior:prior,replyID:replyID,allowReuse:allowReuse,keep:keep,image:image,compact:compact,varied:varied,limit:limit,emit:emit)
        #endif
    }
    /// The last reply ran out of room or went in circles before it was done.
    private(set) var unfinished=false
    private var heard=(id:UUID(),said:[String:String]())
    private func reply(_ prompt:String,rules:String,prior:[Turn],replyID:UUID,allowReuse:Bool,keep:Bool,image:Data?,compact:Bool,varied:Bool,limit:Int,emit:@escaping (String)->Void)async throws {
        #if os(iOS)
        defer {MLX.Memory.clearCache()}
        #endif
        // Within one reply, the same words read again give the same answer, so they are read once.
        let same=varied || allowReuse || image != nil ? nil:"\(limit)\(compact)\n"+rules+"\n\n"+prior.map(\.text).joined(separator:"\n")+"\n\n"+prompt
        if heard.id != replyID {heard=(replyID,[:])}
        if let same,let answer=heard.said[same] {emit(answer);return}
        try Task.checkCancellation()
        let container=try await prepare()
        let version=generation
        try Task.checkCancellation()
        #if os(iOS)
        // A warm model can still be short of room for a new prompt or photo.
        if os_proc_available_memory()<750_000_000 {
            cache=nil
            MLX.Memory.clearCache()
        }
        let headroom=os_proc_available_memory()
        guard headroom > (image == nil ? 384_000_000 : 640_000_000) else {throw LocalIssue.memory}
        #elseif MAPPED
        let headroom=ProcessInfo.processInfo.environment["HEADROOM"].flatMap(Int.init) ?? .max
        #endif
        // The speed helper reads new text in one pass, at about half a megabyte per token.
        func helperFits(_ bytes:Int)->Bool {
            #if os(iOS) || MAPPED
            return bytes/3*600_000+600_000_000<min(headroom,2_500_000_000)
            #else
            return true
            #endif
        }
        let session:ChatSession
        let historySize:Int
        let helped:Bool
        reusedSession=false
        let canRemember=allowReuse && image==nil && !varied
        if let last=cache,canRemember,last.lastReply==prior.last?.id,
           last.instructions==rules,last.compact==compact,last.characters+prompt.count<=Self.memory,
           !last.helped || helperFits(prompt.utf8.count) {
            reusedSession=true
            session=last.session
            historySize=last.characters
            helped=last.helped
        } else {
            let space=Self.memory*3/4
            var budget=space
            var history=[MLXLMCommon.Chat.Message]()
            for (age,turn) in prior.reversed().enumerated() where budget>0 {
                // What the user said stays whole for as long as it fits. Older replies shrink to their opening.
                let n=min(turn.user || age<2 ? space/3 : 360,budget)
                let text=turn.text.count<=n ? turn.text : turn.user || age<2 ? String(turn.text.prefix(n/3))+" … "+String(turn.text.suffix(n-n/3)) : String(turn.text.prefix(n))+" …"
                history.insert(turn.user ? .user(text):.assistant(text),at:0)
                budget-=min(budget,text.count)
            }
            if history.count%2==1 {history.removeFirst()}
            historySize=space-budget
            // Greedy with no repetition penalty scored best and stopped the second-guessing
            // loops (Tests/AppEval). Only Retry samples, so it can give a different answer.
            let fits=helperFits(prompt.utf8.count+rules.utf8.count+history.reduce(0){$0+$1.content.utf8.count})
            helped=helper != nil && !varied && fits
            let guess=varied || !fits ? nil : try helper.map{try SpeculativeDecodingConfig(mtpDrafter:$0,blockSize:2)}
            var parameters=GenerateParameters(maxTokens:limit,temperature:varied ? 0.6 : 0,topP:varied ? 0.9 : 1)
            #if os(iOS) || MAPPED
            // The same chip draws the screen. Short steps leave it gaps, or typing and scrolling stutter.
            parameters.prefill = .init(stepSize:headroom<750_000_000 ? 64:Self.step)
            #endif
            // shortcut: only the fixed check instructions are saved, add others when they repeat as often.
            let ready=compact && image==nil && history.isEmpty && (Self.fixed.contains(rules) || rules.hasPrefix(Store.shown)) ? try await prime(rules,container):nil
            session=ready.map{ChatSession(container,cache:$0.cache.map{$0.copy()},state:$0.state,generateParameters:parameters,additionalContext:["enable_thinking":false])} ?? ChatSession(container,instructions:rules,history:history,speculativeDecoding:guess,generateParameters:parameters,
                // Qwen3.5 reasons aloud unless told not to. Other templates ignore this.
                additionalContext:["enable_thinking":false])
        }
        cache=nil
        var picture:UserInput.Image?
        if let image {
            guard let ci=CIImage(data:image) else{throw LocalIssue.picture}
            let scale=min(1,672/max(ci.extent.width,ci.extent.height))
            picture = .ciImage(ci.transformed(by:CGAffineTransform(scaleX:scale,y:scale)))
        }
        var answer=""
        var lastUpdate=0.0
        var looped=false,pieces=0
        unfinished=false
        @MainActor func consume() async throws {
            for try await token in session.streamResponse(to:prompt,images:picture.map{[$0]} ?? []) {
                try Task.checkCancellation()
                guard ProcessInfo.processInfo.thermalState.rawValue<2 else{throw LocalIssue.heat}
            #if os(iOS)
                if ProcessInfo.processInfo.systemUptime-lastUpdate>0.06 && os_proc_available_memory()<192_000_000 {
                    if !answer.isEmpty {emit(answer)}
                    throw LocalIssue.memory
                }
            #endif
                answer+=token
                pieces+=1
                let now=ProcessInfo.processInfo.systemUptime
                if now-lastUpdate>0.06 {
                    // Keep the useful part of a reply that starts repeating itself.
                    if looping(answer){answer=beforeRepeat(answer);looped=true;break}
                    emit(answer);lastUpdate=now
                }
            }
        }
        #if os(iOS)
        try await inference.run(consume,drain:{await session.synchronize()})
        #else
        // A stopped reply may still be using the graphics chip. Let it finish before the next one starts.
        do {try await consume()} catch {await session.synchronize();throw error}
        // A cancelled stream can also just end, without an error.
        if looped || Task.isCancelled {await session.synchronize()}
        #endif
        // A piece can hold more than one token, so close to the limit counts as reaching it.
        unfinished=looped || pieces>=limit*19/20
        emit(answer)
        try Task.checkCancellation()
        if let same,!answer.isEmpty {heard.said[same]=answer}
        if answer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {throw LocalIssue.empty}
        let size=historySize+prompt.count+answer.count
        #if os(iOS)
        guard os_proc_available_memory()>750_000_000 else{return}
        #endif
        // A session keeps its model in memory, so one from a model that was dropped mid-reply must go too.
        // Notes and one-off instructions would confuse later replies, so a session that holds them is not kept.
        if canRemember && keep && !looped && version==generation && size<=Self.memory {
            cache=Cache(session:session,lastReply:replyID,instructions:rules,compact:compact,characters:size,helped:helped)
        }
    }
    #else
    var installed:Bool {false}
    nonisolated static let room=1024
    var unfinished:Bool {false}
    func warmUp() async {}
    var ready:Bool {false}
    func knows(_ q:String,above:Float = -0.5) async throws->String? {nil}
    func title(_ turns:[Turn]) async -> String? {nil}
    func unload(){}
    func generate(_ prompt:String,rules:String,prior:[Turn],replyID:UUID,allowReuse:Bool,keep:Bool=true,image:Data?,compact:Bool=false,varied:Bool=false,limit:Int=1024,emit:(String)->Void)async throws {throw LocalIssue.unavailable}
    #endif
}

// Text up to the first sentence that has already been said.
func beforeRepeat(_ text:String)->String {
    var seen=Set<String>()
    var end=text.endIndex
    text.enumerateSubstrings(in:text.startIndex...,options:.bySentences){sentence,range,_,stop in
        let words=tokens(sentence ?? "")
        if words.count>=4 && !seen.insert(words.joined(separator:" ")).inserted {end=range.lowerBound;stop=true}
    }
    return String(text[..<end]).replacingOccurrences(of:#"\n\s*\d+\.\s*$"#,with:"",options:.regularExpression).trimmingCharacters(in:.whitespacesAndNewlines)
}

// Detect repeated multi-word loops even when a counter changes each iteration.
func looping(_ text:String)->Bool {
    guard text.count>240 else{return false}
    // A list that goes round again: 67 "decisions" of Clarence Thomas were three cases on repeat.
    var lines=[String:Int]()
    for line in text.split(separator:"\n").dropLast() where line.first?.isNumber==true {
        let said=tokens(String(line)).dropFirst()
        if said.count>=8 {lines[said.joined(separator:" "),default:0]+=1}
    }
    if lines.values.contains(where:{$0>1}) {return true}
    let words=tokens(String(text.suffix(1600)))
    // A times table changes its numbers on every line. Only many such lines count as a loop.
    let shapes=words.map{$0.first?.isNumber==true ? "#" : $0}
    for n in 5...18 {
        for (list,times) in [(words,5),(shapes,14)] where list.count>=n*times {
            let suffix=list.suffix(n*times)
            if Set(suffix).count>=4 && suffix.dropFirst(n).elementsEqual(suffix.dropLast(n)){return true}
        }
    }
    return false
}
import Foundation
import CoreGraphics
import ImageIO

// Measure saturated regions on a small sRGB grid. Skip gradients and low-confidence
// areas rather than labeling backgrounds or deducing object identity.
func colorEvidence(_ bytes:Data)->String {
    guard let source=CGImageSourceCreateWithData(bytes as CFData,nil),
          let img=CGImageSourceCreateThumbnailAtIndex(source,0,[
            kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,
            kCGImageSourceThumbnailMaxPixelSize:160
          ] as CFDictionary),
          let space=CGColorSpace(name:CGColorSpace.sRGB),
          let grid=CGContext(data:nil,width:48,height:48,bitsPerComponent:8,bytesPerRow:192,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
          let data=grid.data else{return ""}
    grid.draw(img,in:CGRect(x:0,y:0,width:48,height:48))
    let pixel=data.assumingMemoryBound(to:UInt8.self)
    var notes=[String]()
    for side in 0...1 {
        var counts=[String:Int]()
        for y in 0..<48 {
            for x in 0..<24 {
                let j=4*(y*48+x+24*side)
                let r=Double(pixel[j]),g=Double(pixel[j+1]),b=Double(pixel[j+2])
                let high=max(r,g,b),diff=high-min(r,g,b)
                if pixel[j+3]<240 || high<90 || diff<80 {continue}
                var h=high==r ? (g-b)/diff : high==g ? 2+(b-r)/diff : 4+(r-g)/diff
                if h<0 {h+=6}
                let name=["red","orange","yellow","green","cyan","blue","purple","pink","red"][[18,46,72,160,200,256,296,342].filter{h*60>=Double($0)}.count]
                counts[name,default:0]+=1
            }
        }
        if let peak=counts.max(by:{$0.value<$1.value}),peak.value>=75,peak.value*5>=counts.values.reduce(0,+)*4 {
            notes.append((side==0 ? "left":"right")+" half "+peak.key)
        }
    }
    return notes.isEmpty ? "" : "Measured dominant vivid colors, possibly background: "+notes.joined(separator:", ")+".\n"
}
