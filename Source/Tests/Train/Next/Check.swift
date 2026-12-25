import Foundation
import JavaScriptCore
@main struct Check {
    @MainActor static func main() throws {
        let context=JSContext()!
        context.exceptionHandler = { _,error in fatalError(error!.toString()) }
        context.evaluateScript(try String(contentsOfFile:"Tutor.js",encoding:.utf8))
        let tests=try String(contentsOfFile:"Tests/Train/Next/check.cjs",encoding:.utf8).split(separator:"\n").dropFirst().joined(separator:"\n")
        let count=context.evaluateScript("""
        const plan=planTurn, console={log(){}},assert={equal(a,b,q){if(a!==b)throw Error(q+' '+a+' != '+b)}};
        """+"\n"+tests+"\ntotal")!
        precondition(count.toInt32()>950)
        precondition(Store.requestedWords("Write a six-word slogan.")==6)
        precondition(Store.requestedWords("Use exactly 10 words.")==10)
        precondition(Store.requestedWords("Summarize these words") == nil)
        precondition(Store.wordCount("I'm ready for take-off.")==4)
        print("JavaScriptCore",count.toInt32(),"and word-count checks passed")
    }
}
