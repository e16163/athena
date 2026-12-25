import Foundation
// Typing effect, chat titles and chat search. Build with Shared/*.swift.
@main struct ScreenChecks {
    @MainActor static func main() throws {
        func shows(_ text:String,_ count:Int,_ wanted:String){let got=Reply.settled(text,count);precondition(got==wanted,"\(text.prefix(count)) gave \(got)")}
        shows("Hello there friend",8,"Hello there")
        shows("See [[flow:Boil water|Pour]] now",10,"See ")
        shows("See [[vector:3,4]] now",18,"See [[vector:3,4]]")
        shows("Try $$x + y$$ now",7,"Try ")
        shows("A **bold move** here",6,"A **bold**")
        shows("Go:\n| A | B |\n| - | - |\n| 1 | 2 |\nend",10,"Go:")
        shows("Go:\n| A | B |\n| - | - |\n| 1 | 2 |\nend",32,"Go:\n| A | B |\n| - | - |\n| 1 | 2 |")
        shows("Done.",5,"Done.")
        shows("",0,"")
        shows("Use:\n```python\nprint(2**3)\n```\nend",24,"Use:\n```python\nprint(2**3)")
        func blocks(_ text:String,_ wanted:[String]){let got=LessonView(text:text).blocks;precondition(got==wanted,"\(got)")}
        blocks("Use:\n```python\nif x:\n    y = [[1]]\n```\nDone",["Use:","```python\nif x:\n    y = [[1]]\n```","Done"])
        blocks("Use:\n```python\nx = 1",["Use:","```python\nx = 1"])
        blocks("Run `ls` now",["Run `ls` now"])
        blocks("So $6CO_2 + 6H_2O \\rightarrow C_6H_{12}O_6 + 6O_2$. Done",["So","\\[6CO_2 + 6H_2O \\rightarrow C_6H_{12}O_6 + 6O_2\\]","Done"])
        blocks("So \\(x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}\\) works",["So","\\[x = \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}\\]","works"])
        blocks("If $x^2 = 4$ then stop",["If $x^2 = 4$ then stop"])
        blocks("It costs $5 for one and the other shop wants about $10 for it",["It costs $5 for one and the other shop wants about $10 for it"])
        blocks("$$x^2 + y^2 + z^2 + w^2 = r^2 + s^2 + t^2 + u^2$$",["$$x^2 + y^2 + z^2 + w^2 = r^2 + s^2 + t^2 + u^2$$"])
        precondition(Chat.clean("Title: \"Adding Fractions.\"\nMore")=="Adding Fractions")
        precondition(Chat.clean("  ")==nil && Chat.clean(String(repeating:"word ",count:30))==nil)
        let old=try JSONDecoder().decode([Chat].self,from:Data(#"[{"id":"2B0C4F7E-2F0B-4C1C-9C55-0D5E4C2D6A11","turns":[{"id":"2B0C4F7E-2F0B-4C1C-9C55-0D5E4C2D6A12","user":true,"text":"hello","label":"","references":[]}]}]"#.utf8))
        precondition(old[0].title=="hello" && old[0].name==nil)
        var chat=old[0];chat.name="Friendly Greeting"
        precondition(chat.matches("") && chat.matches("HELLO") && chat.matches("greeting friendly") && !chat.matches("fractions"))
        print("Screen checks passed")
    }
}
