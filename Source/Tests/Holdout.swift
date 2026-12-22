import FoundationModels
import AppKit
@main struct Science {
 @MainActor static func main() throws {
    let app=NSApplication.shared
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:480,height:100),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    window.title="Kythori • fresh questions"
    let text=NSTextField(labelWithString:"Preparing 100 paired science questions…")
    text.frame=NSRect(x:16,y:10,width:450,height:65)
    window.contentView?.addSubview(text);window.center();window.makeKeyAndOrderFront(nil)
    let data=try JSONDecoder().decode([[String]].self,from:Data(contentsOf:Bundle.main.url(forResource:"holdout",withExtension:"json")!))
    let idx=Index(data.enumerated().compactMap{$0.element[5].isEmpty ? nil:Passage(source:String($0.offset),text:$0.element[5])})
    let dest=URL.applicationSupportDirectory.appending(path:"KythoriEval")
    try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)
    let file=dest.appending(path:"holdout-results.json")
    _ = Task { @MainActor in
        var results=(try? JSONDecoder().decode([[String]].self,from:Data(contentsOf:file))) ?? []
        let completed=Set(results.map{$0[0]+"-"+$0[1]})
        let letters=["A","B","C","D"]
        outer: for (i,c) in data.enumerated() {
            let correct=(i*37+17+i/4)%4
            var options=Array(c[1...3])
            options.insert(c[4],at:correct)
            let prompt=c[0]+"\n"+zip(letters,options).map{$0+". "+$1}.joined(separator:"\n")
            let check=ChoiceCheck(prompt)
            let passage=check?.evidence(idx)
            let refs=selective(c[0],idx)
            let suggestion=passage.flatMap{check?.match($0)}.map{letters[$0]} ?? "-"
            let flags=[passage == nil ? "weak":"strong",suggestion]
            for mode in (i%2==0 ? ["base","library"]:["library","base"]) {
                if completed.contains(String(i)+"-"+mode) {continue}
                if mode=="library" && refs.isEmpty {continue}
                if !window.isVisible || ProcessInfo.processInfo.thermalState.rawValue>=2 {break outer}
                let session=LanguageModelSession(instructions:"Choose the best answer to the science question. Use any relevant notes. Reply with exactly one letter A, B, C or D. No explanation.")
                let input=(mode=="base" ? "" : refs.map{$0.text}.joined(separator:"\n")+"\n")+prompt
                let start=ProcessInfo.processInfo.systemUptime
                var answer=""
                do {answer=try await session.respond(to:input,options:GenerationOptions(samplingMode:.greedy,maximumResponseTokens:6)).content}
                catch {answer="ERROR"}
                let ms=Int((ProcessInfo.processInfo.systemUptime-start)*1000)
                results.append([String(i),mode,letters[correct],String(answer.prefix(20)),String(ms),refs.map{$0.source}.joined(separator:",")]+flags)
            }
            if i%5==4 {
                try JSONEncoder().encode(results).write(to:file,options:.atomic)
                text.stringValue="\(i+1) / 100 pairs · on device\nClose to stop."
                try await Task.sleep(for:.milliseconds(350))
            }
        }
        try JSONEncoder().encode(results).write(to:file,options:.atomic)
        app.terminate(nil)
    }
    app.run()
 }
}

extension ChoiceCheck {
    func match(_ ref:Passage)->Int? {
        let avoid=Set(["not","except","false","least","opposite","incorrect","never","without","untrue"])
        guard avoid.isDisjoint(with:tokens(question)) else{return nil}
        let passage=" "+Reference.key(ref.text)+" "
        let stem=" "+Reference.key(question)+" "
        let hits=options.indices.filter{passage.contains(" "+Reference.key(options[$0])+" ")}
        guard hits.count==1,let n=hits.first else{return nil}
        let option=Reference.key(options[n])
        guard option.count>=4,!stem.contains(" "+option+" ") else{return nil}
        return n
    }
}
