// swiftc Shared/Wiki.swift Shared/Search.swift Tests/ReplyCheck.swift -lsqlite3 -o /tmp/replycheck && /tmp/replycheck
import Foundation
@main struct ReplyCheck {
    static func main() async {
        let known=Set(Wiki.evidence("Mike Ross is a college dropout in Suits, set in New York City. Guatemala 1971 Roger Federer won 20 titles, 1,250 matches"))
        func ok(_ yes:Bool,_ what:String) {if !yes {print("FAILED",what);exit(1)}}
        ok(Wiki.unsupported("It is a Guatemalan chain from 1971.",known).isEmpty,"related word")
        ok(Wiki.unsupported("Federer won 1,250 matches.",known).isEmpty,"comma number")
        ok(Wiki.unsupported("Federer won 14 titles.",known)==["14"],"wrong number")
        ok(Wiki.checked("Mike Ross is a dropout. He attended the University of Texas.",known,done:true)=="Mike Ross is a dropout.","made-up detail")
        ok(Wiki.checked("Federer won 14 titles.",known,done:true).contains("double-checking"),"made-up answer")
        ok(Wiki.checked("Mike Ross is a dropout. He lives in New",known,done:false)=="Mike Ross is a dropout.","half sentence waits")
        ok(!Wiki.wants("that makes no sense",followsUp:false) && !Wiki.wants("whats wrong here: for i in range(5) print(i)",followsUp:false),"not a lookup")
        ok(Wiki.wants("30th president of the us?",followsUp:false) && Wiki.wants("when did javascript come out",followsUp:false),"a lookup")
        ok(Wiki.disputes("nah hes born in kenya ur wrong") && !Wiki.disputes("no i said paris") && !Wiki.disputes("no what is the capital"),"pushback")
        ok(!Wiki.wants("hypotenuse is 26 and one leg is 10, whats the other leg",followsUp:false) && !Wiki.wants("$1500 at 4% simple interest for 3 years, how much interest",followsUp:false),"sums are worked out")
        ok(!Wiki.wants("A rope is 20 meters long. I cut off a quarter and then half of what is left. How long is the remaining piece?",followsUp:false),"one-number sum")
        for q in ["Lena is older than Hana. Yara is older than Lena. Who is the oldest?","If today is Monday, what day will it be in 10 days?","plural of ox","how many r's are in strawberry","good night","Rosa is older than Sam, who is 11. Exactly how old is Rosa?"] {ok(!Wiki.wants(q,followsUp:false),q)}
        for q in ["what is a binary star","who wrote good night moon","what is the plural society","hey who is messi","yo where is jollibee from","nice france population"] {ok(Wiki.wants(q,followsUp:false),q)}
        ok(!Wiki.wants("whats my dog called",followsUp:true) && Wiki.wants("tell me more about him",followsUp:true),"the user's own facts")
        for q in ["what time is it right now","Push it back an hour and a half.","what temp should pork chops be cooked to","how do i cook rice"] {ok(!Wiki.wants(q,followsUp:true),q)}
        ok(Wiki.wants("what did captain cook discover",followsUp:false),"Captain Cook")
        ok(!Wiki.wants("which of those 3 is an island",followsUp:true) && Wiki.wants("who won the 2014 and 2018 world cups",followsUp:false),"answered from the chat")
        ok(!Wiki.counted("how many world cups has ronaldo won","Ronaldo has won one World Cup in 2016.",["He won the 2016 European Championship.","He played at five World Cups."]),"made-up count")
        ok(Wiki.counted("how many legs does a spider have","Spiders have eight legs.",["Spiders have 8 legs."]) && Wiki.counted("who is messi","He won 8.",[]),"real count")
        ok(Wiki.unsupported("It was designed by Paul Rand.",Set(["random","design","it","was","by"])).contains("Rand"),"a short name must match exactly")
        ok(Wiki.checked("Dwight D. Eisenhower was married to Mamie Eisenhower.",Set(Wiki.evidence("Dwight D. Eisenhower")),done:true).contains("Mamie"),"an initial is not the end")
        ok(Wiki.checked("The first woman on the U.S. Supreme Court was Sandra.",Set(Wiki.evidence("first woman Supreme Court Sandra U.S.")),done:true).hasSuffix("Sandra."),"U.S.")
        ok(Wiki.age("how old is she",["Taylor Alison Swift (born December 13, 1989) is an American singer."],now:Date(timeIntervalSince1970:1_798_200_000))?.hasPrefix("37")==true,"age")
        ok(Wiki.age("how old is he",["Abraham Lincoln (February 12, 1809 – April 15, 1865) was born in Kentucky."])==nil,"no age for the dead")
        ok(!Wiki.counted("how many world cups does ronaldo have","Ronaldo has won one FIFA World Cup.",["One of the greatest players in the world, he won one Nations League and appeared at the World Cup."]),"one beside something else")
        ok(Wiki.counted("how many rings does jordan have","Jordan has 6 rings.",["He won six NBA championships with the Chicago Bulls."]) && Wiki.counted("how many world cups has pele won","Pele won three.",["the only player to win three World Cup tournaments"]),"real titles")
        ok(Wiki.titles(Wiki.counting("i meant ronaldo","how many world cups has tonaldo won")) != nil && Wiki.counting("i meant the dog","who is lassie")=="i meant the dog","a correction keeps the count")
        ok(Wiki.elided("how many did he make it to","how many world cups has messi won")=="how many world cups did he make it to","a left-out thing is filled in")
        ok(Wiki.plainly("Not bad, not bad kid, do you know where Justin Bieber went to school?",followsUp:true)=="where Justin Bieber went to school?","chat before a question")
        ok(Wiki.plainly("How many mvps?",followsUp:true)=="How many mvps have they won?" && Wiki.plainly("how many moons does it have",followsUp:true)=="how many moons does it have","a bare count")
        ok(Wiki.plainly("Good goy, what is a goy?",followsUp:true)=="what is goy?" && Wiki.plainly("In France, what is the capital",followsUp:true)=="In France, what is the capital","small talk first")
        ok(Wiki.plainly("Nice, who much doe smcgregor weigh?",followsUp:true)=="how much does mcgregor weigh?","quick typing")
        ok(Wiki.disputes("Once again, incorrect.") && Wiki.disputes("You should know,") && Wiki.disputes("You didn’t answer my question about mcgregor, and u made up Geist again") && !Wiki.disputes("Nice, how much does mcgregor weigh? And are u sure about Geist?"),"telling it that it is wrong")
        ok(Wiki.claims("where did he go to school","He attended the University of Gothenburg.",["he"])==["gothenburg"] && Wiki.claims("how many are there","There are two.",[])==["two"],"what an answer rests on")
        // Needs the fact file: pass its path to run these.
        if CommandLine.arguments.count>1 {
            let w=Wiki(URL(fileURLWithPath:CommandLine.arguments[1]))
            ok(await w.vouched("where was abraham lincoln born","Abraham Lincoln was born in Hodgenville, Kentucky.",[]),"a true detail is cleared")
            let tokyo=await w.find("how many people live there",topic:"Japan",before:"whats the capital of japan",said:"The capital of Japan is Tokyo.")
            ok(tokyo.notes.first?.source.hasSuffix("Tokyo")==true,"there is Tokyo")
            let macron=await w.find("how old is he",topic:"President of France",before:"who is the president of france",said:"The president of France is Emmanuel Macron, who took office in 2017.")
            ok(macron.notes.first?.source.hasSuffix("Emmanuel Macron")==true,"he is Macron")
            let (ronaldo,serena)=(await w.lines("Cristiano Ronaldo"),await w.lines("Serena Williams"))
            ok(Wiki.tally("how many world cups has ronaldo won",ronaldo).isEmpty && Wiki.tally("how many grand slams has serena williams won",serena).first?.contains("23 major")==true,"title totals")
            ok(!Wiki.counted("how many world cups has ronaldo won","Cristiano Ronaldo has won one FIFA World Cup.",ronaldo),"no World Cup for Ronaldo")
            let (kane,brady)=(await w.lines("Harry Kane"),await w.lines("Tom Brady"))
            ok(Wiki.none("how many world cups has ronaldo won",ronaldo) && Wiki.none("how many world cups has harry kane won",kane),"zero World Cups")
            ok(!Wiki.none("how many super bowls has tom brady won",brady) && !Wiki.none("how many ballon dors has ronaldo won",ronaldo),"not zero")
            let radiant=await w.find("How many radiants are there",topic:"Valorant",before:"What is the highest rank on valorant,",said:"The highest rank on Valorant is Radiant.")
            ok(radiant.notes.first?.source.hasSuffix("Valorant")==true,"Radiant is still about Valorant")
            let nobody=await w.find("Who is Cinna davis")
            ok(await w.unknown("Who is Cinna davis",nobody)=="Cinna davis","an unknown name")
            let walt=await w.find("Who is Walt pinkman"),gates=await w.find("who is bill gates")
            ok(await w.mistaken("Who is Walt pinkman",walt)?.page=="Jesse Pinkman","two people blended into one")
            ok(await w.mistaken("who is bill gates",gates)==nil,"a real name")
            let (rule,area)=(await w.find("What is rule 41"),await w.find("what is area 51"))
            ok(await w.unknown("What is rule 41",rule)=="rule 41","an unknown rule")
            ok(await w.unknown("what is area 51",area)==nil,"Area 51")
            for q in ["what is thornwick syndrome","who painted the weeping cartographer","what is the halvorsen paradox in chess","what was the copper accord of quillmoor","who directed the crimson lighthouse keeper"] {let n=await w.unknown(q,await w.find(q));ok(n != nil,"made up: "+q)}
            for q in ["what is the hottest planet","who discovered gravity","who assassinated jfk","who invented the light bulb","what is supply and demand","what is marfan syndrome","who painted the last supper","whats the hardest natural substance","who invented peanut butter","what is the powerhouse of the cell","who wrote the great gatsby","what is a healthy breakfast"] {let n=await w.unknown(q,await w.find(q));ok(n==nil,"real: "+q+" "+(n ?? ""))}
            ok(!Wiki.related("who is patrick mahomes wife","Patrick Mahomes is married to Travis Kelce.",["Patrick Mahomes is a quarterback.","In 2025, Mahomes and Travis Kelce opened a steakhouse."]) && Wiki.related("who is patrick mahomes wife","He is married to Brittany Matthews.",["Patrick Mahomes is a quarterback.","Mahomes proposed to Brittany Matthews, his high school sweetheart."]) && Wiki.related("who is lebron james wife","LeBron James is married to Savannah Brinson.",["LeBron James is a player.","On September 14, 2013, he married Savannah Brinson in San Diego."]),"family needs a line")
            let two=await w.find("who is taylor swift and where was she born")
            ok(two.notes.first?.source.hasSuffix("Taylor Swift")==true && two.notes.contains{$0.text.contains("Pennsylvania")},"two questions at once")
            let jordan=await w.find("how tall is jordan",topic:"Michael Jordan",before:"who is michael jordan",said:"Michael Jordan is a former basketball player.")
            ok(jordan.notes.first?.source.hasSuffix("Michael Jordan")==true,"Jordan is still the player")
            ok((await w.find("what high school did kobe go to")).notes.first?.source.hasSuffix("Kobe Bryant")==true,"Kobe the person")
            ok((await w.find("what is the best selling game ever")).fixes.isEmpty,"game is not a typo")
            ok(!Wiki.wants("Hmm surprised you got that one, impressive,",followsUp:true),"praise")
            for (q,page) in [("what genre is the tempest","The Tempest"),("what is the population of north waales","North Wales"),("where did pope urabn viii die","Pope Urban VIII"),("what year was jsssica hull born","Jessica Hull"),("who sings not all heroes wear cahes","Not All Heroes Wear Capes"),("whos the 6th president","John Quincy Adams")] {
                let r=await w.find(q)
                ok(r.notes.first?.source.hasSuffix(page)==true,q)
            }
            ok(Wiki.counted("how many people live there","About 14,254,039 people live there.",["population total: 14,254,039"]),"people is population")
            let dna=await w.find("what does dna stand for")
            ok(dna.fixes.isEmpty && dna.notes.first?.text.contains("Deoxyribonucleic")==true,"dna stands for")
            ok(!(await w.vouched("who designed the nike swoosh","The Nike Swoosh was designed by Paul Rand.",[])),"a false one is not")
        }
        print("Reply checks passed")
    }
}
