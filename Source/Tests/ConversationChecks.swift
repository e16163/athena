import Foundation

@main struct ConversationChecks {
    @MainActor static func main() throws {
        let folder=URL.temporaryDirectory.appending(path:UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:folder)}
        let app=Store(directory:folder)
        let lib=Reference(url:URL(fileURLWithPath:"Knowledge.json"))
        let places=LocalPlaces(root:URL(fileURLWithPath:FileManager.default.currentDirectoryPath),extra:nil)
        let examples=["where is hangry joes originally from","Who started Hangry Joe’s?","How old is Hangry Joe's Hot Chicken?"]
        for q in examples {
            precondition(lib.entity(q)?.detail.contains("Ashland, Virginia")==true)
            precondition(places.search(q,origin:nil)==nil)
        }
        for q in ["hello hru","a hangry person named Joe","Nintendo and Hangry Joe’s","Why does ice float?"] {
            precondition(lib.entity(q)==nil)
        }
        let old="I’m offline, I can't provide information."
        precondition(Store.needsRecovery(old,question:"hello hru"))
        precondition(Store.needsRecovery("I cannot answer without internet.",question:examples[0]))
        precondition(!Store.needsRecovery(old,question:"weather right now?"))
        precondition(!Store.needsRecovery("Where do you live?",question:"hello hru"))
        let turns=[Turn(user:true,text:"Call me Ben"),Turn(user:false,text:"Sure!"),Turn(user:true,text:"Hi"),Turn(user:false,text:old)]
        precondition(app.chatContext(turns).map(\.text)==["Call me Ben","Sure!"])
        print("Entity, routing, retry and history checks passed. Apple model available:",app.available)
    }
}
