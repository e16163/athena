import Foundation
import JavaScriptCore
import CoreImage
import ImageIO
import Vision
#if canImport(MLXVLM)
import MLXVLM
import Metal
import MLXLMCommon
import Tokenizers
import os

// Only load tokenizers from the same local folder as the bundled weights.
struct LocalVocabulary:MLXLMCommon.TokenizerLoader {
    func load(from directory:URL) async throws -> any MLXLMCommon.Tokenizer {
        let tokens=try await Tokenizers.AutoTokenizer.from(modelFolder:directory)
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
#endif

struct Lesson {
    let calculation: (kind:String,text:String)?
    let compact:Bool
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
    @MainActor init(_ question:String,_ turns:[Turn]){
        let history=turns.enumerated().map{ index,turn in
            index < turns.count-6 ? (turn.user ? String(turn.text.prefix(320)) : "") : String(turn.text.suffix(1100))
        }
        let result=Self.planner?.call(withArguments:[question,history,LocalTutor.helperFolder != nil])?.toDictionary()
        if let tool=result?["tool"] as? [String:String],let kind=tool["kind"],let text=tool["text"] {
            calculation=(kind,text)
        } else if let country=Reference.shared.reverseCapital(question) {
            calculation=(country.source,country.title)
        } else {calculation=nil}
        compact=result?["compact"] as? Bool ?? false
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
        case .graphics:return "The local model needs access to a Metal graphics device."
        case .memory:return "Qwen needs more memory than is available. Close other apps and retry, or choose Apple from the model menu."
        case .missingQwen:return "The bundled Qwen model or adapter is missing. Reinstall Athena or select Apple."
        case .unavailable:return "The system model is unavailable. Check Apple Intelligence and its language and model downloads."
        case .picture:return "No readable text found. Visual reasoning needs the local Qwen model."
        case .heat:return "The device is warm. Let it cool before retrying."
        case .empty:return "The local model returned an empty response."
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
    }
    private var cache:Cache?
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
    func unload(){
        generation += 1
        pending?.cancel()
        pending=nil
        cache=nil
        container=nil
        helper=nil
    }
    // Typing and Send share the same load, even when Send arrives mid-load.
    func warmUp() async {
        guard container==nil,pending==nil,
              !ProcessInfo.processInfo.isLowPowerModeEnabled,
              ProcessInfo.processInfo.thermalState == .nominal else{return}
        _ = try? await prepare()
    }
    private func prepare() async throws -> ModelContainer {
        guard let folder else{throw LocalIssue.missingQwen}
        guard ProcessInfo.processInfo.thermalState.rawValue<2 else{throw LocalIssue.heat}
        if let container {return container}
        let version=generation
        if pending==nil {
            guard MTLCreateSystemDefaultDevice() != nil else{throw LocalIssue.graphics}
            #if os(iOS)
            guard os_proc_available_memory() > (Self.helperFolder == nil ? 2_700_000_000 : 4_100_000_000) else{throw LocalIssue.memory}
            #else
            guard ProcessInfo.processInfo.physicalMemory>=8_000_000_000 else{throw LocalIssue.memory}
            #endif
            // Warm-up and Send must share adapter installation as well as base loading.
            pending=Task {
                let loaded=try await VLMModelFactory.shared.loadContainer(from:folder,using:LocalVocabulary())
                try Task.checkCancellation()
                let adapter=Bundle.main.url(forResource:"TutorAdapter",withExtension:nil)
                #if os(iOS)
                if Self.helperFolder != nil && adapter == nil {throw LocalIssue.missingQwen}
                #endif
                if let url=adapter {
                    try await loaded.perform{try LoRAContainer.from(directory:url).load(into:$0.model)}
                }
                try Task.checkCancellation()
                if let url=Self.helperFolder {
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
        let loaded=try await pending.value
        guard version==generation else{throw CancellationError()}
        container=loaded
        return loaded
    }
    func generate(_ prompt:String,rules:String,prior:[Turn],replyID:UUID,allowReuse:Bool,image:Data?,compact:Bool=false,varied:Bool=false,limit:Int=LocalTutor.helperFolder==nil ? 1024 : 4096,emit:(String)->Void)async throws {
        let container=try await prepare()
        try Task.checkCancellation()
        let session:ChatSession
        let historySize:Int
        reusedSession=false
        let canRemember=allowReuse && image==nil && !varied
        if let last=cache,canRemember,last.lastReply==prior.last?.id,
           last.instructions==rules,last.compact==compact,last.characters+prompt.count<=Self.memory {
            reusedSession=true
            session=last.session
            historySize=last.characters
        } else {
            let space=Self.memory*3/4
            var budget=space
            var history=[MLXLMCommon.Chat.Message]()
            for turn in prior.suffix(space/450).reversed() where budget>0 {
                let n=min(space/3,budget)
                let text=turn.text.count<=n ? turn.text : String(turn.text.prefix(n/3))+" … "+String(turn.text.suffix(n-n/3))
                history.insert(turn.user ? .user(text):.assistant(text),at:0)
                budget-=text.count
            }
            if history.count%2==1 {history.removeFirst()}
            historySize=space-budget
            // Greedy with no repetition penalty scored best and stopped the second-guessing
            // loops (Tests/AppEval). Only Retry samples, so it can give a different answer.
            let guess=varied ? nil : try helper.map{try SpeculativeDecodingConfig(mtpDrafter:$0,blockSize:2)}
            session=ChatSession(container,instructions:rules,history:history,speculativeDecoding:guess,generateParameters:.init(
                maxTokens:limit,temperature:varied ? 0.6 : 0,topP:varied ? 0.9 : 1),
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
        var looped=false
        for try await token in session.streamResponse(to:prompt,images:picture.map{[$0]} ?? []) {
            try Task.checkCancellation()
            guard ProcessInfo.processInfo.thermalState.rawValue<2 else{throw LocalIssue.heat}
            answer+=token
            let now=ProcessInfo.processInfo.systemUptime
            if now-lastUpdate>0.06 {
                // Keep the useful part of a reply that starts repeating itself.
                if looping(answer){answer=beforeRepeat(answer);looped=true;break}
                emit(answer);lastUpdate=now
            }
        }
        emit(answer)
        try Task.checkCancellation()
        if answer.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {throw LocalIssue.empty}
        let size=historySize+prompt.count+answer.count
        if canRemember && !looped && size<=Self.memory {
            cache=Cache(session:session,lastReply:replyID,instructions:rules,compact:compact,characters:size)
        }
    }
    #else
    var installed:Bool {false}
    func warmUp() async {}
    func unload(){}
    func generate(_ prompt:String,rules:String,prior:[Turn],replyID:UUID,allowReuse:Bool,image:Data?,compact:Bool=false,varied:Bool=false,limit:Int=1024,emit:(String)->Void)async throws {throw LocalIssue.unavailable}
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
    return String(text[..<end]).trimmingCharacters(in:.whitespacesAndNewlines)
}

// Detect repeated multi-word loops even when a counter changes each iteration.
func looping(_ text:String)->Bool {
    guard text.count>240 else{return false}
    let words=tokens(String(text.suffix(720))).map{$0.first?.isNumber==true ? "#" : $0}
    for n in 5...18 where words.count>=n*5 {
        let suffix=words.suffix(n*5)
        if Set(suffix).count>=4 && suffix.dropFirst(n).elementsEqual(suffix.dropLast(n)){return true}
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
