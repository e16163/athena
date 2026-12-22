import Foundation
extension Reference {
    // A narrow topic match avoids injecting an unrelated fact on every turn.
    func context(_ input:String)->[Passage] {
        let key=" "+Self.key(input)+" "
        guard key.count<1400 else{return []}
        let stop:Set<String>=["lead","mercury","iron","silver","gold","carbon","turkey","georgia","chad","jordan","dominica","india","china","america","mali","neon"]
        let canUseElement=key.contains(" element ") || key.contains(" atomic ") || key.contains(" periodic ") || key.contains(" proton") || key.contains(" symbol")
        let canUseCountry=key.contains(" capital") || key.contains(" continent") || key.contains(" countr") || key.contains(" region")
        let matches=names.compactMap { name,id -> (String,Int)? in
            guard name.count>=4,key.contains(" "+name+" ") else{return nil}
            let category=cards[id].category
            if category=="Geography" && !canUseCountry{return nil}
            if category=="Chemistry" && !canUseElement && stop.contains(name){return nil}
            return (name,id)
        }.sorted{$0.0.count==$1.0.count ? $0.0<$1.0 : $0.0.count>$1.0.count}
        var selected=[String](), results=[Passage]()
        for (name,id) in matches {
            if selected.contains(where:{(" "+$0+" ").contains(" "+name+" ")}) || results.contains(cards[id].passage){continue}
            results.append(cards[id].passage);selected.append(name)
            if results.count==2 {break}
        }
        return results
    }
}
