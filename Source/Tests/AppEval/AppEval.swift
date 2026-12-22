// Developer-only. Runs questions through the real Store and MLX engine in an isolated
// folder. usage: AppEval in.json out.json.
import AppKit
struct Case:Codable {let cat:String,accept:String,turns:[String],image:String?}
struct Row:Codable {let cat:String,accept:String,turns:[String],answer:String,label:String,firstMS:Int,totalMS:Int}
@main struct AppEval {
    @MainActor static func main() {
        let args=CommandLine.arguments
        let cases=try! JSONDecoder().decode([Case].self,from:Data(contentsOf:URL(fileURLWithPath:args[1])))
        let app=NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            let folder=URL.temporaryDirectory.appending(path:"athena-eval-"+UUID().uuidString)
            let store=Store(directory:folder)
            store.allowModelFallback=false
            await store.tutor.warmUp()
            var rows=[Row]()
            for c in cases {
                store.new()
                var ms=0
                for q in c.turns {
                    while ProcessInfo.processInfo.thermalState.rawValue>=2 {try? await Task.sleep(for:.seconds(5))}
                    store.draft=q
                    if let path=c.image {store.attached=try! Data(contentsOf:URL(fileURLWithPath:path))}
                    let start=ProcessInfo.processInfo.systemUptime
                    store.send()
                    await store.task?.value
                    ms=Int((ProcessInfo.processInfo.systemUptime-start)*1000)
                }
                let t=store.current?.turns.last
                rows.append(Row(cat:c.cat,accept:c.accept,turns:c.turns,answer:t?.text ?? "",label:t?.label ?? "",firstMS:store.firstTextMS ?? 0,totalMS:ms))
                try! JSONEncoder().encode(rows).write(to:URL(fileURLWithPath:args[2]))
            }
            store.tutor.unload()
            try? FileManager.default.removeItem(at:folder)
            exit(0)
        }
        app.run()
    }
}
