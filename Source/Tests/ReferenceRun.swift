import AppKit
import FoundationModels
@main struct ReferenceRun {
 @MainActor static func main() throws {
    let app=NSApplication.shared
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:470,height:115),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    window.title="Kythori • Apple baseline"
    let text=NSTextField(labelWithString:"Preparing offline test…")
    text.frame=NSRect(x:20,y:15,width:430,height:80)
    window.contentView?.addSubview(text)
    window.center();window.makeKeyAndOrderFront(nil)
    let data=try JSONDecoder().decode([String:[[String]]].self,from:Data(contentsOf:Bundle.main.url(forResource:"Knowledge",withExtension:"json")!))
    var cases=[[String]]()
    for e in data["elems"]! {
        cases.append(["number","What is the atomic number of "+e[2]+"?",e[0]])
        cases.append(["symbol","What is the chemical symbol for "+e[2]+"?",e[1]])
    }
    for g in data["geo"]! {cases.append(["capital","What is the capital of "+g[0]+"?",g[1]])}
    let dest=URL.applicationSupportDirectory.appending(path:"KythoriEval")
    try FileManager.default.createDirectory(at:dest,withIntermediateDirectories:true)
    let file=dest.appending(path:"baseline.json")
    Task { @MainActor in
        var results=[[String]]()
        for c in cases {
            if ProcessInfo.processInfo.thermalState.rawValue >= 2 {text.stringValue="Paused due to temperature."; break}
            var row=c
            let session=LanguageModelSession(instructions:"Answer with just the value requested, no explanation, no punctuation. For atomic numbers use digits. If unsure say unknown.")
            let start=ProcessInfo.processInfo.systemUptime
            do {row.append(try await session.respond(to:c[1],options:GenerationOptions(samplingMode:.greedy,maximumResponseTokens:22)).content)}
            catch {row.append("ERROR")}
            row.append(String(Int((ProcessInfo.processInfo.systemUptime-start)*1000)))
            results.append(row)
            if results.count%10==0 {
                try JSONEncoder().encode(results).write(to:file,options:.atomic)
                text.stringValue="\(results.count) of \(cases.count) · one local request at a time\nClose the window to stop."
                try await Task.sleep(for:.milliseconds(350))
            }
            if !window.isVisible {break}
        }
        try JSONEncoder().encode(results).write(to:file,options:.atomic)
        text.stringValue="Finished \(results.count) of \(cases.count). Results saved locally."
        try await Task.sleep(for:.seconds(1))
        app.terminate(nil)
    }
    app.run()
 }
}
