import FoundationModels
import AppKit
@main struct Science {
 @MainActor static func main() throws {
    let app=NSApplication.shared
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:480,height:100),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    window.title="Kythori • transfer study"
    let text=NSTextField(labelWithString:"Preparing independent science questions…")
    text.frame=NSRect(x:16,y:10,width:450,height:65)
    window.contentView?.addSubview(text);window.center();window.makeKeyAndOrderFront(nil)
    let data=try JSONDecoder().decode([[String]].self,from:Data(contentsOf:Bundle.main.url(forResource:"transfer",withExtension:"json")!))
    let library=Reference.shared
    let dest=URL.applicationSupportDirectory.appending(path:"KythoriEval")
    try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)
    let file=dest.appending(path:"transfer-results.json")
    _ = Task { @MainActor in
        var results=[[String]]()
        let letters=["A","B","C","D"]
        outer: for (i,c) in data.enumerated() {
            let prompt=c[2]+"\n"+zip(letters,c[3...6]).map{$0+". "+$1}.joined(separator:"\n")
            let refs=library.context(prompt)
            for mode in (i%2==0 ? ["base","library"]:["library","base"]) {
                if mode=="library" && refs.isEmpty {continue}
                if !window.isVisible || ProcessInfo.processInfo.thermalState.rawValue>=2 {break outer}
                let session=LanguageModelSession(instructions:"Choose the best answer to the science question. Use any relevant notes. Reply with exactly one letter A, B, C or D. No explanation.")
                let input=(mode=="base" ? "" : refs.map{$0.text}.joined(separator:"\n")+"\n")+prompt
                let start=ProcessInfo.processInfo.systemUptime
                var answer=""
                do {answer=try await session.respond(to:input,options:GenerationOptions(samplingMode:.greedy,maximumResponseTokens:6)).content}
                catch {answer="ERROR"}
                let ms=Int((ProcessInfo.processInfo.systemUptime-start)*1000)
                results.append([String(i),mode,c[7],String(answer.prefix(20)),String(ms),c[0],c[1]])
            }
            if i%5==4 {
                try JSONEncoder().encode(results).write(to:file,options:.atomic)
                text.stringValue="\(i+1) / 188 pairs · on device\nClose to stop."
                try await Task.sleep(for:.milliseconds(350))
            }
        }
        try JSONEncoder().encode(results).write(to:file,options:.atomic)
        app.terminate(nil)
    }
    app.run()
 }
}
