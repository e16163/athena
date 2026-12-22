import Foundation
@main struct Test {
 static func main() throws {
    for (input,result) in [("2+3*4","14"),("(374 × 829) ÷ 2","155023"),("-(-2.5+7)","-4.5")] {
        var a=Arithmetic(input)
        precondition(a.answer()==result)
    }
    var b=Arithmetic("2/0")
    precondition(b.answer()?.contains("zero")==true)
    let file=URL.temporaryDirectory.appending(path:UUID().uuidString+".txt")
    defer {try? FileManager.default.removeItem(at:file)}
    try "Cây hấp thụ nước qua rễ. The moon influences tides.".write(to:file,atomically:true,encoding:.utf8)
    let docs=try readLocal(file)
    let idx=Index(docs)
    precondition(idx.search("cay hap thu nuoc").1.first?.text.contains("rễ")==true)
    precondition(idx.search("tides").1.first?.text.contains("moon")==true)
    precondition(idx.search("football").1.isEmpty)
    let test=Archive(chats:[Chat(turns:[Turn(user:true,text:"test")])],docs:docs)
    let loaded=try JSONDecoder().decode(Archive.self,from:JSONEncoder().encode(test))
    precondition(loaded.docs==docs && loaded.chats[0].turns[0].text=="test")
    let bold=rich("A **bold** word\nNext")
    precondition(String(bold.characters)=="A bold word\nNext")
    precondition(bold.runs.contains{$0.inlinePresentationIntent?.contains(.stronglyEmphasized)==true})
    precondition(String(rich("Use `**literal**`").characters)=="Use **literal**")
    let evidence=[Passage(source:"notes",text:"Lake Arin is 60 meters deep in the 2022 survey.")]
    precondition(missingDetail("How deep is Lake Aren?",evidence))
    precondition(!missingDetail("How Deep Is Lake Arin?",evidence))
    precondition(!missingDetail("What Is The Depth?",evidence))
    precondition(missingDetail("What depth was reported in 2024?",evidence))
    precondition(!missingDetail("How deep is Lake Arin in 2022?",evidence))
    let library=Reference(url:URL(fileURLWithPath:"Knowledge.json"))
    precondition(library.cards.count==654)
    precondition(Set(library.cards.map(\.id)).count==654)
    precondition(library.lookup("What is the capital of the United States?")?.0=="Washington, D.C.")
    precondition(library.lookup("What is the atomic number of aluminum?")?.0=="13")
    precondition(library.lookup("What is Planck’s constant?")?.0.contains("6.62607015")==true)
    precondition(library.lookup("What's the capital of the Philippines?")?.0=="Manila")
    precondition(library.lookup("Explain why the iron age mattered") == nil)
    precondition(library.lookup("Why does the moon have phases?") == nil)
    precondition(library.lookup("What is the capital of Guinea-Bissau?")?.0=="Bissau")
    precondition(library.lookup("Compare oxygen and hydrogen") == nil)
    precondition(library.lookup("What is mercury?") == nil)
    precondition(library.lookup("Atomic number of hydrogen")?.1.detail.contains("1 proton)")==true)
    precondition(library.lookup("Symbol of gold")?.0=="Au")
    precondition(library.lookup("What is the atomic weight of oganesson?")?.0=="No assigned standard atomic weight")
    let sample="Which planet has a prominent ring system?\nA. Venus\nB. Saturn\nC. Earth\nD. Mars"
    let quiz=ChoiceCheck(sample)!
    precondition(quiz.display("B. Saturn")=="**B.** Saturn")
    precondition(quiz.display("Because").contains("couldn’t"))
    precondition(ChoiceCheck("Explain the seasons")==nil)
    precondition(quiz.evidence(Index([Passage(source:"wrong",text:"Venus and Mars and Saturn.")]))==nil)
    precondition(quiz.evidence(Index([Passage(source:"right",text:"Saturn is a planet with a prominent ring system.")]))?.source=="right")
    precondition(ChoiceCheck(sample.replacingOccurrences(of:"Mars",with:"Earth")) != nil)
    print("36 checks passed")
 }
}
