import Foundation
import MLXLMCommon
@main struct Encode {
    @MainActor static func main() async throws {
        let t=try await LocalVocabulary().load(from:Bundle.main.resourceURL!.appending(path:"TutorModel"))
        let inputs=try JSONDecoder().decode([[String]].self,from:FileHandle.standardInput.readDataToEndOfFile())
        var rows=[[Int]]()
        var calculations=[Int:String]()
        let training=ProcessInfo.processInfo.environment["TARGETS"]=="1"
        for var sequence in inputs {
            let answer=training ? sequence.removeLast() : ""
            let question=sequence.last!
            let prior=sequence.dropLast().enumerated().map{Turn(user:$0.offset%2==0,text:$0.element)}
            let lesson=Lesson(question,prior)
            var arithmetic=Arithmetic(question)
            let exact=lesson.calculation?.text ?? (question.range(of:#"\d\s+\d"#,options:.regularExpression)==nil ? arithmetic.answer() : nil)
            if let result=exact, ProcessInfo.processInfo.environment["CHECK_TOOLS"] != nil {
                let dir=URL.temporaryDirectory.appending(path:UUID().uuidString)
                defer {try? FileManager.default.removeItem(at:dir)}
                let store=Store(directory:dir)
                store.draft=question
                store.send()
                precondition(!store.busy && store.current?.turns.last?.text==result)
                calculations[rows.count]=result
            }
            var messages:[[String:any Sendable]]=[["role":"system","content":lesson.rules]]
            for turn in prior {messages.append(["role":turn.user ? "user":"assistant","content":turn.text])}
            let prefix=Reference.shared.entity(question).map{"Background facts for relevant questions only: "+$0.detail+"\nUser: "} ?? ""
            messages.append(["role":"user","content":prefix+lesson.current])
            let ids=try t.applyChatTemplate(messages:messages,tools:nil,additionalContext:nil)
            if training {
                let targets=t.encode(text:answer,addSpecialTokens:false)+[151645]
                rows.append([lesson.compact ? 1 : 0, ids.count]+ids+targets)
            } else { rows.append(ids) }
        }
        if let path=ProcessInfo.processInfo.environment["CHECK_TOOLS"] {
            try JSONEncoder().encode(calculations).write(to:URL(fileURLWithPath:path))
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(rows))
    }
}
