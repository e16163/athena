import Foundation

struct ChoiceCheck {
    let question:String
    let options:[String]
    init?(_ input:String) {
        let lines=input.components(separatedBy:.newlines).map{$0.trimmingCharacters(in:.whitespaces)}.filter{!$0.isEmpty}
        guard lines.count==5 else{return nil}
        var items=[String]()
        for (letter,line) in zip("ABCD",lines.dropFirst()) {
            guard line.hasPrefix("\(letter). ") || line.hasPrefix("\(letter)) ") else{return nil}
            items.append(String(line.dropFirst(3)))
        }
        guard !items.contains(where:{$0.trimmingCharacters(in:.whitespaces).isEmpty}) else{return nil}
        question=lines[0]
        options=items
    }
    func evidence(_ index:Index)->Passage? {
        guard Set(options).count==4,let ref=selective(question,index).first else{return nil}
        let keys=Set(tokens(question).map(plain).filter{$0.count>3})
        let overlap=keys.intersection(Set(tokens(ref.text).map(plain)))
        return !keys.isEmpty && overlap.count*5>=keys.count*3 ? ref:nil
    }
    static let rules="Choose the best answer to the science question. Use any relevant notes. Reply with exactly one letter A, B, C or D. No explanation."
    func display(_ reply:String)->String {
        let answer=reply.trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:"*.")))
        for (i,letter) in ["A","B","C","D"].enumerated() {
            if answer==letter || answer.hasPrefix(letter+". ") {
                return "**"+letter+".** "+options[i]
            }
        }
        return "I couldn’t identify a single choice. Try asking in Chat."
    }
}
