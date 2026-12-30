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
        let cups=["2018 FIFA World Cup","2026 FIFA World Cup","2018 FIFA World Cup final","France national football team"].map{Passage(source:Wiki.source+$0,text:$0)}
        ok(Wiki.rightYear("Who was the captain of France in the 2018 World Cup?",cups).count==3,"other year's page goes")
        ok(Wiki.rightYear("Who won the World Cup after 2018?",cups).count==4 && Wiki.rightYear("Who won in 2018 and 2026?",cups).count==4 && Wiki.rightYear("Who won in 2018?",[cups[1]]).count==1,"other years stay when wanted")
        let page=["He made Oppenheimer and The Odyssey.","The former won him Academy Awards.","He lives in London."]
        ok(Wiki.rooted(page[1],page)==page[0]+" "+page[1] && Wiki.rooted(page[2],page)==page[2] && Wiki.rooted(page[1],["birth date: 1970",page[1]])==page[1],"the former keeps its line")
        let lead=["Bijan Robinson (born January 30, 2002) is an American professional football running back for the Atlanta Falcons of the National Football League (NFL)."]
        ok(Wiki.introduces("Who is Bijan Robinson?","Bijan Robinson is an American professional football running back for the Atlanta Falcons in the NFL.","Bijan Robinson",lead),"who is")
        ok(!Wiki.introduces("Who is Bijan Robinson?","Bijan Robinson is a running back for the Dallas Cowboys.","Bijan Robinson",lead),"wrong team")
        ok(!Wiki.introduces("Who is the brother of Bijan Robinson?","Bijan Robinson is an American football running back.","Bijan Robinson",lead),"not who is")
        let clan=["Bijan Robinson","Dunta Robinson","2023 NFL draft","Tim Cook"].map{Passage(source:Wiki.source+$0,text:$0)}
        ok(Wiki.onePerson("What was Bijan Robinson's draft pick?",clan).map{String($0.source.dropFirst(Wiki.source.count))}==["Bijan Robinson","2023 NFL draft","Tim Cook"],"one Robinson")
        ok(Wiki.onePerson("Who is the brother of Bijan Robinson?",clan).count==4 && Wiki.onePerson("Which Robinson was drafted first?",clan).count==4,"family stays")
        ok(Wiki.onePerson("who is tim cook",["Tim Cook","Tim Cook (historian)"].map{Passage(source:Wiki.source+$0,text:$0)}).count==1,"one Tim Cook")
        ok(Wiki.rankedWork("which album won adele her first grammy") && !Wiki.rankedWork("what is the largest planet") && !Wiki.rankedWork("who wrote the album 21"),"ranked work")
        func note(_ s:String,_ t:String)->Passage {Passage(source:Wiki.source+s,text:t)}
        let cup="Who was the captain of France in the 2018 World Cup?"
        ok(Wiki.otherYear(cup,"Didier Deschamps was the captain of France in the 2018 World Cup.",[note("France national football team","During the captaincy of Didier Deschamps, Les Bleus won the 1998 World Cup and Euro 2000.")]),"1998 captain")
        ok(Wiki.otherYear(cup,"France's captain in the 2018 World Cup was Kylian Mbappé.",[note("2026 FIFA World Cup","France captain Kylian Mbappé won his second Golden Boot.")]),"2026 captain")
        ok(!Wiki.otherYear(cup,"Hugo Lloris was the captain.",[note("Hugo Lloris","He captained France from 2012.")]),"captain since")
        ok(!Wiki.otherYear("Who was the US president in 1995?","Bill Clinton was the president in 1995.",[note("Bill Clinton","President of the United States, 1993 to 2001.")]),"year inside a term")
        ok(!Wiki.onlyNames("What's my name?","What's My Name? (Rihanna song)") && !Wiki.onlyNames("who am i","Who Am I?"),"about the user")
        ok(["nice","ok cool","thanks","that's cool","ok thanks bro","fair enough"].allSatisfy(Wiki.own),"a reaction")
        ok(!["what is nice","is that true","cool runnings","why is that right","who is good charlotte"].contains(where:Wiki.own),"not a reaction")
        ok(Wiki.onlyNames("I mean what about Bruno mars","Bruno Mars"),"just a name")
        ok(Wiki.denies("which sea is so salty people float in it","No sea is so salty that people can float in it."),"denied a which")
        ok(!Wiki.denies("which country has no army","No country has fewer than Costa Rica."),"asked with a no")
        let sang=["Johann Ignaz Ludwig Fischer (c. 18 August 1745 – 10 July 1825) was a German opera singer.","Ludwig Fischer was born in Mainz.","He sang in Vienna from 1780."]
        ok(Wiki.misplaced("Where did Johann Ignaz Ludwig Fischer die?","Johann Ignaz Ludwig Fischer died in Vienna.",sang),"sang there, not died there")
        ok(!Wiki.misplaced("Where was Ludwig Fischer born?","He was born in Mainz.",sang),"born there")
        ok(!Wiki.misplaced("Where did Chopin die?","Chopin died in Paris, France.",["death place: Paris, France"]),"infobox")
        ok(!Wiki.misplaced("Where is Vienna?","Vienna is in Austria.",[]),"not about a death")
        ok(!Wiki.otherYear("Who won the 2018 World Cup?","France won the 2018 World Cup.",[note("2018 FIFA World Cup","France beat Croatia.")]),"right year")
        let block=String(repeating:"Linear algebra helps machines learn from data. ",count:12)+"Mrs. Smith agrees."
        let parts=LessonBlock.spaced(block).components(separatedBy:"\n\n")
        ok(parts.count==4 && parts.allSatisfy{$0.count<260},"long block is split: "+parts.map{String($0.count)}.joined(separator:","))
        ok(LessonBlock.spaced(String(block.prefix(300))).hasPrefix(parts[0]+"\n\n"),"split does not move while writing")
        let point="1. "+String(repeating:"word ",count:12)
        ok(LessonBlock.spaced(point+"\n"+point+"\n"+point).components(separatedBy:"\n\n").count==3 && LessonBlock.spaced("- milk\n- eggs")=="- milk\n- eggs","long list items get space")
        ok(LessonBlock.spaced("- "+block)=="- "+block && LessonBlock.spaced("Short. Answer.")=="Short. Answer.","lists and short answers stay")
        for (q,t) in [("Yes, what role did it play during ww1","what role did it play during ww1"),("Hmm u should tbh, what about canada","what about canada"),("Good job tbh, uh what about the country Panama","what about the country Panama"),("no, i mean the river","no, i mean the river"),("nice france population","nice france population"),("what is the good, bad and ugly","what is the good, bad and ugly")] {ok(Wiki.unprefaced(q)==t,"opening reaction: "+q)}
        for (q,t) in [("Hmmm, Bruno Mars?","Bruno Mars"),("ok what about marie curie","Marie Curie"),("titanic","Titanic (1997 film)")] {ok(Wiki.onlyNames(q,t),"only a name: "+q)}
        for q in ["how old is bruno mars","bruno mars songs","what is his most popular album"] {ok(!Wiki.onlyNames(q,"Bruno Mars"),"a question: "+q)}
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
            let mercury=await w.proposed("Mercury","closest planet to the sun").first?.title,metal=await w.proposed("Mercury","what metal is liquid at room temperature").first?.title
            ok(mercury=="Mercury (planet)" && metal=="Mercury (element)","the Mercury that was meant")
            let matrix=await w.find("what is a matrix in math");ok(matrix.fixes["a"]==nil,"a matrix is not the S matrix")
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
        ok(Wiki.age("how old was jfk when he died",["John Fitzgerald Kennedy (May 29, 1917 – November 22, 1963) was"])=="46 years old at death","age at death")
        ok(Wiki.same("George Orwell's 1984").contains("orwell"),"possessive name")
        ok(Wiki.nameless("who killed macbeth","In the play, Macbeth is killed offstage during a duel."),"names nobody")
        ok(!Wiki.nameless("who killed macbeth","Macduff kills Macbeth."),"names someone")
        ok(Wiki.gap("is russia bigger than canada",[("Russia",["area km2: 17,098,246"]),("Canada",["area km2: 9984670"])])?.contains("7,113,576")==true,"area gap")
        ok(Wiki.gap("is russia bigger than canada",[("Russia",["area km2: 17,098,246"]),("Canada",["capital: Ottawa"])])==nil,"no gap without both")
        ok(Wiki.unsupported("The lawyer was Daniel O'Connell.",["the","lawyer","was","daniel","oconnell"]).isEmpty,"O name")
        ok(Wiki.righted("Is Jeff Bezos richer than Elon?","Yes, Elon Musk is richer than Jeff Bezos.").hasPrefix("No"),"yes that means no")
        ok(Wiki.righted("is russia bigger than canada","Yes, Russia is bigger than Canada.").hasPrefix("Yes"),"yes that means yes")
        ok(Wiki.counted("How many Nobel prizes did Marie Curie win?","Marie Curie won two Nobel Prizes.",["Curie was the first person to win a Nobel Prize twice"]),"twice is two")
        ok(Wiki.counted("How many championships has Lewis Hamilton won?","He has won seven World Drivers' Championship titles.",["a joint-record seven Formula One World Drivers' Championship titles"]),"drivers' titles")
        ok(Wiki.counted("How many people died when the Titanic sank?","About 1,496 people died.",["it is generally accepted that 1,496 persons died in the disaster"]),"persons died")
        ok(!Wiki.counted("How many people died when the Titanic sank?","About 2,500 people died.",["it is generally accepted that 1,496 persons died in the disaster"]),"wrong count of deaths")
        ok(Wiki.fate("What happened to Lee Harvey Oswald?",["Oswald murdered a police officer.","Oswald himself was murdered by Jack Ruby."])==["Oswald himself was murdered by Jack Ruby."],"fate is what was done to him")
        ok(Wiki.topmost("what is the highest grossing movie ever",["Avatar was a hit.","Endgame is also the highest-grossing film."])==["Endgame is also the highest-grossing film."],"superlative line")
        ok(Wiki.counted("How many kids did Kanye West have?","He has four.",["with whom he has four children"]),"kids are children")
        ok(Wiki.total("how many grand slams did serena williams win","Serena Williams",["Williams won 73 singles titles, including 23 major women's singles titles.","Williams tied Graf's record of 22 Grand Slam titles."])==23,"total is their own")
        ok(Wiki.total("how many super bowls did tom brady win","Tom Brady",["Brady has the record for most wins with 10 Super Bowl appearances."])==nil,"appearances are not wins")
        ok(Wiki.itself("who made you") && Wiki.itself("are you chatgpt") && !Wiki.itself("who made the iphone"),"questions about Athena")
        ok(Wiki.denies("what is the income tax rate for indiana","Indiana does not have a state income tax."),"denies what was asked")
        ok(!Wiki.denies("is a tomato a vegetable","No, a tomato is not a vegetable."),"no is an answer to yes or no")
        ok(!Wiki.denies("which bird can't fly","The ostrich does not fly."),"asked for a not")
        ok(Wiki.has("Russell won 11 championships, the most of any player",Wiki.extreme("who has the most rings in the nba")!),"rings are championships")
        ok(!Wiki.has("Jordan scored the most points",Wiki.extreme("who has the most rings in the nba")!),"points are not rings")
        ok(Wiki.together("They won in 2015, beating the Bears 17-13.",Set(Wiki.evidence("bears")),["In 2015 they beat the Bears 17-13."]),"one line has it all")
        ok(!Wiki.together("They won in 2015, beating the Bears 17-13.",Set(Wiki.evidence("bears")),["In 2015 they moved.","They beat the Bears 17-13 in 1991."]),"two lines stitched into one fact")
        ok(Wiki.wants("the cast of beauty and the beast tv series",followsUp:false) && !Wiki.wants("the weather is so very nice today",followsUp:false),"typed like a search")
        ok(Wiki.wants("Who was the president from 1921-1922?",followsUp:false),"years are not a sum")
        ok(Wiki.refuses("did the ancient romans use smartphones","No, they did not.") && !Wiki.refuses("who used smartphones","No one."),"a no to a yes or no question")
        ok(!Wiki.refuses("did napoleon invent it","I'm not sure."),"not sure is not a no")
        ok(Wiki.runnerUp("closest planet to the sun","Venus is the second planet from the Sun."),"second is not closest")
        ok(!Wiki.runnerUp("closest planet to the sun","Mercury is the closest planet to the Sun."),"closest is closest")
        ok(Wiki.scheduled("When does the show start now?",["The show starts at 8 pm."]) && !Wiki.scheduled("When did the war end?",["The war started in 1861."]),"times from the chat")
        ok(Wiki.numberless("what is the formula for methane","It is one carbon atom bonded to four hydrogen atoms.") && !Wiki.numberless("what is the formula for methane","The formula is CH₄."),"a formula")
        ok(Wiki.numberless("what is avogadros number","It is an exact value.") && !Wiki.numberless("what is a prime number","A number with two divisors."),"a constant has a value")
        ok(Wiki.nameless("who is the main character in zelda","The main character in The Legend of Zelda is the protagonist."),"names nobody")
        ok(!Wiki.nameless("who is the main character in zelda","Link is the main character in The Legend of Zelda.") && !Wiki.nameless("who was the first president","The first president was George Washington.") && !Wiki.nameless("who is the current pope","The current pope is Pope Leo XIV."),"names someone")
        ok(!Wiki.wants("what is the quadratic formula",followsUp:false) && Wiki.wants("what is the formula for methane",followsUp:false),"maths formulas are its own work")
        ok(Wiki.wants("In Severance, whom does Mark Scout replace as department head?",followsUp:false) && Wiki.wants("In Season 4, Episode 5 of Gossip Girl, what did Vanessa Abrams steal from Serena?",followsUp:false),"a fact asked the long way round")
        ok(!Wiki.wants("If Tom has 3 apples and Ann has 5, how many do Tom and Ann have?",followsUp:false),"a sum with names in it")
        for q in ["what is the airport code for jackson hole wyoming","when did super smash bros for wii u come out","what's the penguin called in toy story","mrs oleson little house on the prairie actress","law that restored trade with great britain and france"] {ok(Wiki.wants(q,followsUp:false),q)}
        for q in ["what is the 4th letter of the word computer","what is this code doing","write a letter of apology","what can you do","man i am so tired of this today","the book i left in my room was red"] {ok(!Wiki.wants(q,followsUp:false),q)}
        ok(Wiki.figures("+27").isDisjoint(with:Wiki.figures("It is 213.")) && Wiki.figures("1,500 m")==["1500"],"figures")
        ok(Store.moved("What day is my exam now?",["My exam is on Tuesday.","It was pushed back two days."])=="Thursday","a day moved later")
        ok(Store.moved("What day is it now?",["My visit is on Friday.","They pushed it back 3 days."])=="Monday","over the weekend")
        ok(Store.moved("When is the party now?",["The party is on Sunday.","It got moved one day earlier."])=="Saturday","a day moved earlier")
        ok(Store.moved("What day is class?",["Class is on Thursday.","It was moved forward one day to Wednesday."])==nil,"the new day was given")
        ok(Store.moved("What day is it?",["It is on Monday.","It lasts two days."])==nil,"no change of day")
        for q in ["is harvard better than gt at cs","is ucla or usc better for film","iphone vs android which is better"] {ok(Wiki.opines(q) && !Wiki.wants(q,followsUp:false),q)}
        for q in ["who had a better record lebron or jordan","what is the best selling album","is venus hotter than mercury","did france do better than spain in the 2018 world cup"] {ok(!Wiki.opines(q),q)}
        ok(!Wiki.opines("is it better to say who or whom"),"better to")
        let exam=["My exam is on Tuesday.","It was pushed back two days."]
        ok(Store.moved("What day is my exam now?",exam)=="Thursday" && Store.moved("when is it",exam)=="Thursday","moved exam")
        for q in ["When did World War 2 end?","what day was my exam before","when should i start studying for my exam"] {ok(Store.moved(q,exam)==nil,q)}
        ok(Store.moved("when is my exam",["My exam is on Tuesday.","My party was pushed back two days."])==nil,"another thing moved")
        ok(Wiki.unschooled("where did notch go to school","He never finished high school.") && !Wiki.unschooled("where did steve jobs go to college","He dropped out of Reed College."),"unschooled")
        for q in ["In JavaScript what is '5' + 5?","What does len([1,2]) return in Python?","What error does 5/0 raise in Python?","Which Python list method adds one item to the end?"] {ok(Wiki.codes(q),q)}
        for q in ["who created python","when did java come out","who made JavaScript","what does a python eat in the wild"] {ok(!Wiki.codes(q),q)}
        print("Reply checks passed")
    }
}
