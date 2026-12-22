import Foundation

struct Card:Identifiable {
    var id:String {category+" • "+title}
    let category:String
    let title:String
    let detail:String
    let source:String
    var passage:Passage {Passage(source:source,text:detail)}
}
struct Reference {
    static let shared=Reference(url:Bundle.main.url(forResource:"Knowledge",withExtension:"json"))
    private var entities=[String:Card]()
    static func normalized(_ text:String)->String {
        key(text.replacingOccurrences(of:"’",with:"").replacingOccurrences(of:"'",with:""))
    }
    func reverseCapital(_ text:String)->Card? {
        let q=Self.key(text)
        for ending in [" is the capital of what country"," is the capital of which country"] {
            for suffix in [""," name only"," one word"] where q.hasSuffix(ending+suffix) {
                let city=String(q.dropLast(ending.count+suffix.count))
                let matches=cards.filter { $0.category=="Geography" && Self.key($0.detail).hasPrefix(city+" is the capital of ") }
                if matches.count==1 {return matches[0]}
            }
        }
        return nil
    }
    func entity(_ text:String)->Card? {
        let words=" "+Self.normalized(text)+" "
        let matches=Set(entities.compactMap { words.contains(" "+$0.key+" ") ? $0.value.id : nil })
        guard matches.count==1 else{return nil}
        return entities.values.first{matches.contains($0.id)}
    }
    var cards=[Card]()
    var fields=[String:(String,Int)]()
    var names=[String:Int]()
    static func key(_ s:String)->String {tokens(s).map(plain).joined(separator:" ")}
    init(url:URL?) {
        guard let url,let raw=try? Data(contentsOf:url),let d=try? JSONDecoder().decode([String:[[String]]].self,from:raw) else{return}
        for row in d["entities"] ?? [] where row.count>=3 {
            let card=Card(category:"Background",title:row[0],detail:row[1],source:row[2])
            for alias in [row[0]] + Array(row.dropFirst(3)) {entities[Self.normalized(alias)]=card}
        }
        for e in d["elems"] ?? [] {
            let n=e[2],symbol=e[1],num=e[0],weight=e[3],i=cards.count
            let extra=weight=="—" ? "No standard atomic weight assigned." : "Standard atomic weight: "+weight+"."
            cards.append(Card(category:"Chemistry",title:n.capitalized+" · "+symbol,detail:"\(n.capitalized) has symbol \(symbol) and atomic number \(num) (\(num) proton\(num=="1" ? "" : "s")). "+extra,source:"CIAAW · Standard Atomic Weights, 2024"))
            var aliases=[n,symbol.lowercased()]
            if let alt=["aluminium":"aluminum","caesium":"cesium","sulfur":"sulphur","tungsten":"wolfram"][n]{aliases.append(alt)}
            names[n]=i
            for a in aliases {
                fields["number:"+a]=(num,i)
                fields["symbol:"+a]=(symbol,i)
                fields["weight:"+a]=(weight=="—" ? "No assigned standard atomic weight" : weight,i)
            }
            fields["element:"+num]=(n.capitalized,i)
            fields["element:"+symbol.lowercased()]=(n.capitalized,i)
        }
        for g in d["geo"] ?? [] {
            let i=cards.count, country=g[0],city=g[1]
            let region=["AS":"Asia","NA":"North America","SA":"South America","AF":"Africa","EU":"Europe","OC":"Oceania"][g[2]] ?? g[2]
            let display = ["United Kingdom","United States","Netherlands","United Arab Emirates","Philippines","Bahamas","Maldives","Solomon Islands","Central African Republic"].contains(country) ? "the "+country : country
            cards.append(Card(category:"Geography",title:country,detail:"\(city) is the capital of \(display). GeoNames region: \(region).",source:"GeoNames · countryInfo, CC BY 4.0"))
            let more=["United States":["us","usa","united states of america","u s","u s a"],"United Kingdom":["uk","u k"],"Turkey":["turkiye"],"Vietnam":["viet nam"],"Ivory Coast":["cote d ivoire"],"Czechia":["czech republic"],"Netherlands":["the netherlands"]]
            for a in [Self.key(country),Self.key(display)]+(more[country] ?? []) {
                names[a]=i
                fields["capital:"+a]=(city,i)
                fields["region:"+a]=(region,i)
            }
        }
        for c in d["cons"] ?? [] {
            let i=cards.count, k=Self.key(c[0])
            let value=c[1]+(c[3].isEmpty ? "":" "+c[3])
            let note=c[2]=="(exact)" ? (c[1].contains("...") ? "Exact value. Ellipsis marks truncated digits." : "Exact value.") : "Standard uncertainty: "+c[2]+"."
            cards.append(Card(category:"Physics",title:c[0],detail:c[0]+" = "+value+". "+note,source:"NIST · 2022 CODATA"))
            names[k]=i
            fields["constant:"+k]=(value,i)
        }
        for (a,b) in ["speed of light":"speed of light in vacuum","planck s constant":"planck constant","avogadro s number":"avogadro constant","avogadro number":"avogadro constant","gravitational constant":"newtonian constant of gravitation","boltzmann s constant":"boltzmann constant","mass of an electron":"electron mass","mass of a proton":"proton mass"]{
            fields["constant:"+a]=fields["constant:"+b]
        }
    }
    func lookup(_ input:String)->(String,Card)? {
        guard input.count<180 else{return nil}
        var q=Self.key(input)
        for prefix in ["can you tell me ","please ","tell me ","what is ","what s ","which is ","give me ","find ","name ","the ","value of ","the "] where q.hasPrefix(prefix){q.removeFirst(prefix.count)}
        var key="constant:"+q
        let forms=[("capital city of ","capital"),("capital of ","capital"),("capital for ","capital"),("atomic number of ","number"),("atomic number for ","number"),("atomic number ","number"),("number of protons in ","number"),("chemical symbol of ","symbol"),("chemical symbol for ","symbol"),("symbol for ","symbol"),("symbol of ","symbol"),("standard atomic weight of ","weight"),("atomic weight of ","weight"),("element with atomic number ","element"),("which element has atomic number ","element"),("which element has symbol ","element"),("which element has the symbol ","element"),("element ","element")]
        if let (pre,field)=forms.first(where:{q.hasPrefix($0.0)}) {
            let rest=String(q.dropFirst(pre.count))
            key=field+":"+rest
            if field=="number",Int(rest) != nil {key="element:"+rest}
        } else if q.hasPrefix("how many protons does "),q.hasSuffix(" have") {
            key="number:"+q.dropFirst("how many protons does ".count).dropLast(5)
        } else if q.hasPrefix("what continent is "),q.hasSuffix(" in") {
            key="region:"+q.dropFirst(18).dropLast(3)
        } else if let (suffix,field)=[(" capital","capital"),(" atomic number","number"),(" chemical symbol","symbol"),(" symbol","symbol"),(" atomic weight","weight")].first(where:{q.hasSuffix($0.0)}) {
            var rest=String(q.dropLast(suffix.count))
            if rest.hasSuffix(" s"){rest.removeLast(2)}
            key=field+":"+rest
        }
        if let (value,i)=fields[key]{return(value,cards[i])}
        if let i=names[q],q.count>3,!["lead","mercury","georgia","turkey","jordan","chad","iron","silver","gold"].contains(q) {return(cards[i].detail,cards[i])}
        return nil
    }
}

