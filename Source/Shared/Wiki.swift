import Compression
import Foundation
import SQLite3

/// Athena's long-term memory: an offline encyclopedia built by build_enwiki.py.
/// The model is too small to hold every fact, so it reads a few sentences first and then writes the answer itself.
actor Wiki {
    static let shared=Wiki(Bundle.main.url(forResource:"wiki",withExtension:"sqlite"))
    static let source="Wikipedia · "
    struct Found {
        /// The page asked about, when it did not hold the answer.
        var about:String?
        var notes=[Passage]();var fixes=[String:String]();var unknown:String?;var evidence=Set<String>()}
    private var db:OpaquePointer?
    private var weights=[String:Double]()
    /// All known words of one length, end to end. A million separate arrays took 100 MB.
    private struct Shelf {var bytes=[UInt8](),counts=[Int32](),letters=[UInt32]()}
    private var shelves=[Shelf]()
    private static let filler=Set("a an the to of and or is are was were be been what whats which who whos whom whose when where wheres why how do does did in on it its they for that this about me tell my i you u ur your with by from as at s can could would should name one ever has have had many much please know he she his her him hers their them there so then too also else other aside right yes no not go went get got yk hey hi ok okay bro dude like just really all any some if but out up made make mean meant part thing current currently now today specific specifically detail details explain elaborate info information example examples shorter longer short simple simpler simply more again table list steps summarize describe idk lol lmao bruh fr tbh ngl wat wats whos thx thanks plz pls yo whered".split(separator:" ").map(String.init))
    private static let asks:[(String,[String])]=[
        (#"^(?:whos?|who is) (?:is )?(?:the |now |currently |\w+s (?:prime|president|king|queen|mayor|governor|chancellor|emperor)\b)"#,["incumbent","officeholder"]),
        (#"^(?:what|whats) (?:does|did|do) .+ do$|\bfor a living\b"#,["occupation","profession","industry","products"]),
        (#"\bc[ao]me out\b"#,["released","release","premiere","aired"]),
        (#"^(?:where|wheres|whered) .+ from$|\bcome from\b"#,["birth","born","origin","country","nationality"]),
        (#"^(?:where is|wheres|where are) (?!.*\b(?:from|based|born|headquartered)\b)"#,["location","located","country","city","subdivision"]),
        (#"^(?:what|which|whats) (?:country|state|city) "#,["location","country","subdivision","origin"]),
        (#"\bhow old\b"#,["birth","born","founded"]),
        (#"^(?:when|what year) .+ (?:start|begin|begun|open)\b"#,["founded","established","opened","date"]),
        (#"^(?:when was|what year was|when did) .+ (?:fought|happen|war|battle)\b|^when was the "#,["date","when"])]
    private static let asked=Set("happen happened open opened started start serving serves taste tastes job jobs smart famous founded made wrote owns get got big long old designed underground city town restaurant food movie song book game show mathematician actor singer president governor senator king queen justice married wife husband kids dead alive rich worth".split(separator:" ").map(String.init))
    private static let plainWords=Set("population genre high height studio symbol country countries capital currency language languages kind type color colour size area number year years date time name names called location place origin author writer director founder owner company brand album band actor actress cast character characters episode episodes season seasons net age birthday nationality occupation parents children siblings brother sister son daughter award awards record records stadium league position political party industry products field famous history meaning definition symptoms treatment causes cause ingredients recipe taste price weight speed distance temperature elevation climate religion government leader mayor king flag anthem release released sequel book books novel series show version atomic mass boiling melting point formula state city speak spoken speaks work worked works play played plays won win use used uses live lived lives belong team teams position run runs mean means stand stands".split(separator:" ").map(String.init))
    private static let common=Set("first last best most top second third man woman men women people school wife husband president".split(separator:" ").map(String.init))
    private static let similar=["heavy":["weight","mass"],"fast":["speed"],"deep":["depth"],"far":["distance"],"biggest":["largest"],"tallest":["highest"],"highest":["tallest"],"movie":["film"],"oscar":["academy","award"],"oscars":["academy","award"],"ceo":["chief","executive","key"],"school":["education","university","college","attended","graduated","alma"],"collage":["education","university","college"],"college":["education","university","attended","graduated","alma"],"wife":["spouse","married","proposed","engaged"],"husband":["spouse","married","proposed","engaged"],"girlfriend":["dating","relationship","engaged"],"boyfriend":["dating","relationship","engaged"],"plays":["portrayed","starring","cast"],"originally":["founded","origin"],"based":["headquarters","hq","located","headquartered"],"headquartered":["headquarters","hq"],"born":["birth"],"died":["death"],"die":["death","died","killed","cause"],"old":["birth"],"designed":["architect","designer","design"],"directed":["director"],"wrote":["author","writer","written"],"founder":["founded","founders"],"started":["founded","founder"],"tall":["height","elevation"],"weigh":["weight"],"owns":["owner","parent"],"sings":["artist"],"sang":["artist"],"married":["spouse"],"kids":["children"],"parents":["mother","father"],"played":["portrayed","starring","cast"],"released":["release"],"population":["pop"],"us":["united","american"],"usa":["united"],"uk":["united","british"],"founded":["established"],"movies":["films"],"invented":["inventor"],"made":["created","developer","creator","manufacturer","produced"],"makes":["developer","manufacturer","produced"],"language":["languages"],"money":["currency"],"height":["elevation"],"starred":["starring","cast"],"stars":["starring","cast"],"cost":["budget","price"],"team":["club","clubs"],"position":["positions"],"cause":["causes","caused"],"symptoms":["symptom"],"ingredients":["ingredient","main"],"length":["runtime"],"long":["length","runtime"],"big":["area","size"],"won":["winner","win","champion","result","victory"],"win":["winner","won","champion","result","victory"],"fields":["field"],"field":["fields"],"high":["elevation","height"],"sell":["products"],"sells":["products"]]

    init(_ url:URL?) {
        // immutable=1: the bundle is read only, so SQLite must not try to create lock files beside it.
        guard let url,sqlite3_open_v2(url.absoluteString+"?immutable=1",&db,SQLITE_OPEN_READONLY|SQLITE_OPEN_URI|SQLITE_OPEN_FULLMUTEX,nil)==SQLITE_OK else{db=nil;return}
    }

    private static let shorthand=["skool":"school","colege":"college","collge":"college","univeristy":"university","prezident":"president","wher":"where","teh":"the","eho":"who","woh":"who","hwo":"how","whta":"what","waht":"what","whrte":"where","whre":"where","hte":"the","adn":"and","taht":"that","wut":"what","wich":"which","becuz":"because","rn":"now","presdent":"president","presedent":"president","presidant":"president","ppl":"people","prez":"president","yr":"year","gov":"government","vs":"versus","abt":"about"]
    nonisolated static func words(_ q:String)->[String] {spelled(q).map{shorthand[$0] ?? $0}}
    nonisolated static func telling(_ q:String)->[String] {words(q).filter{!filler.contains($0)}}
    private nonisolated static func spelled(_ q:String)->[String] {
        tokens(q.lowercased().replacingOccurrences(of:"['’‘`]",with:"",options:.regularExpression)
            .replacingOccurrences(of:"æ",with:"ae").replacingOccurrences(of:"œ",with:"oe").replacingOccurrences(of:"ß",with:"ss").replacingOccurrences(of:"đ",with:"d").replacingOccurrences(of:"ø",with:"o").replacingOccurrences(of:"ł",with:"l").replacingOccurrences(of:"ı",with:"i")).map(plain)
    }
    private nonisolated static func has(_ q:String,_ p:String)->Bool {q.range(of:"(?i)"+p,options:.regularExpression) != nil}
    /// "he", "what about…" and "ur wrong" only make sense with the message before.
    nonisolated static func refersBack(_ q:String)->Bool {
        has(q,#"^\W*(?:how|wat|wut|what) (?:abt|bout|abut)\b|\b(?:it|its|he|hes|she|shes|his|her|him|they|their|them|that|thats|this|those|these|there)\b|^\W*(?:and|what about|how about|hbu|or|also|so|why|when|where|no+|nope|nah|yes|yeah|really|sure|be specific|more|else|i mean|i meant)\b|\bwhat else\b"#) || doubts(q)
    }
    nonisolated static func doubts(_ q:String)->Bool {
        // "How much does he weigh? And are you sure?" asks something new first.
        if has(q,#"\b(?:who|what|whats|where|when|which|how)\b[^?]{6,}\?\W*\w"#) {return false}
        return has(q,#"^\W*(?:(?:once )?again|still|that|thats|no|bro|bruh|ok)?\W*(?:once again |still )?(?:wrong|incorrect|false|not (?:right|true|correct))\W*$|^\W*(?:but |bro )?(?:you|u) should know\b|\b(?:didn['’]?t|did not) answer (?:my|the) question\b|\b(?:you|u) (?:just |literally )?made (?:\w+ ){0,3}up\b|\b(?:you|u) (?:just |literally )?made up\b"#) || has(q,#"\b(?:ur|you'?re|you are|u r|u are|thats|that'?s|that is|its|it'?s) (?:so |just |all |confidently |completely )*(?:wrong|incorrect|false|not (?:right|true|correct))\b|\bwrong (?:ans|answer)\b|^\W*(?:nope|nah|wrong|false|incorrect)\W*$|\bmaking (?:\w+ ){0,2}up\b|\b(?:are |r )?(?:you|u) sure\b|\bconfidently wrong\b|\bhallucinat"#)
    }
    /// The user says the last answer is wrong, with or without their own version.
    nonisolated static func disputes(_ q:String)->Bool {
        if has(q,#"\bi (?:said|meant|mean|asked|want|wanted)\b|\bmy (?:name|dog|cat|friend|mom|dad|birthday)\b"#) || q.count>160 {return false}
        if doubts(q) {return true}
        if has(q,#"\b(?:who|what|whats|which|when|where|why|how)\b"#) {return false}
        return has(q,#"^\W*(?:no+|nah|nope|actually)\b.*\b(?:is|its|it's|was|were|are|hes|he|she|shes|did|didnt|does|won|has|had)\b|^\W*(?:yes|ya|yea|yeah)\b\W*(?:it|they|u|you|we|he|she|there|its|hes|that)\b.*\b(?:is|are|was|were|do|does|did|can|has|have|proven|true)\b|\bi thought (?:it|he|she|they)\b|\bmy (?:teacher|book|textbook) (?:said|says)\b"#)
    }
    /// Factual questions and bare names. Personal, creative, coding and language requests are the model's own work.
    nonisolated static func wants(_ q:String,followsUp:Bool)->Bool {
        let q=q.replacingOccurrences(of:#"(?i)\bwher\b"#,with:"where",options:.regularExpression).replacingOccurrences(of:#"\bwen(?= (?:did|was|is|were|does|do|will)\b)"#,with:"when",options:.regularExpression).replacingOccurrences(of:#"(?i)\bhu(?= (?:is|was|won|scored|made|plays|wrote)\b)"#,with:"who",options:.regularExpression)
            .replacingOccurrences(of:#"\b([A-Za-z])\.([A-Za-z])\.(?:([A-Za-z])\.)?"#,with:"$1$2$3",options:.regularExpression)
        let body=q.replacingOccurrences(of:#"(?i)^\W*(?:(?:hey|hi|yo|ok|okay|so|and|please|athena|bro|hm+|quick question|(?:can|could) (?:you|u) tell me|do (?:you|u|y)\s?k(?:now)?|tell me|i wonder|remind me)[\s,.:]+)+"#,with:"",options:.regularExpression)
        // Recipes and cooking are the model's own work.
        if has(q,#"\b(?:to|i|you|u|we|be|for) (?:\w+ )?(?:cook|bake|grill|roast|boil|fry|reheat)\b|^\W*(?:cook|bake|grill|roast|boil|fry|reheat)\b|\b(?:recipe|pancakes?|medium rare)\b|\bbe cooked\b"#),q.count<200 {return false}
        if has(q,#"^\W*(?:how|hwo) (?:to|do i|do you|can i) (?:make|take|fix|clean|get|set|turn|change|install|remove|tie|use)\b"#) {return false}
        guard q.count<200,!q.contains("\n"),!has(q,#"^\W*(?:please |can you |could you |help me )*write\b"#),!has(q,#"\b(?:draw|plot|graph|poem|story|email|essay|translate|synonym|antonym|rhyme|spell|quiz|teach me|should i|recommend|suggest|calculate|solve)\b|\b(?:alphabetical|in order|reverse order|numerals?|dashes|letters?|sentences?|paragraph|bullets?|rewrite|summari[sz]e|spelled|uppercase|lowercase|capital letters|shorter|longer|rephrase)\b|\bin (?:spanish|french|german|italian|japanese|chinese|korean|vietnamese|latin|portuguese)\b|[=+*^<>{}\[\]]|\w\([^)]*\)|\d\s*[-/x%]\s*\d"#) else{return false}
        // "When did JavaScript come out" is history. "How do I sort in JavaScript" is not.
        if has(q,#"\b(?:code|function|python|javascript|java|sql|html|css|regex|error|exception)\b|c\+\+"#),!has(body,#"^\W*(?:who|when|what year)\b"#),!has(body,#"^\W*what(?:s|'s| is) (?:the )?(?:[\w-]+ )?(?:function|code|python|javascript|java|sql|html|css)\W*$"#) {return false}
        // Two or more amounts is a sum to work out. Years and "20th" are not amounts.
        let amounts=q.replacingOccurrences(of:#"(?<![$£€\d.,])(?:1[0-9]|20)\d\d\b(?!\s*%)|\d+(?:st|nd|rd|th)\b"#,with:"",options:.regularExpression)
        if amounts.ranges(of:#/\d+(?:[.,]\d+)*/#).count>1 {return false}
        // "A rope is 20 meters. I cut off half. How long is it?" is a sum too, with one number written as a word.
        if amounts.contains(where:\.isNumber),has(q,#"[.,;!] (?:exactly |about )?(?:how|what|so how) "#) || has(q,#"\b(?:half|quarter|third|twice|double|triple|each|every|left|remain(?:s|ing)?|altogether|in total|per)\b"#),has(q,#"\b(?:how (?:many|much|long|far|old|fast)|what)\b"#),!has(body,#"^\W*(?:who|when|which|what year)\b"#),q.contains(". ") || has(q,#"\b(?:left|remain(?:s|ing)?|altogether|in total)\b"#) {return false}
        // "Lena is older than Hana. Who is oldest?" gives its own facts and then asks. Nothing outside it helps.
        if has(q,#"^\W*\S+(?: \S+){2,}[.;!] .*\b(?:who|what|which|how|when|where|is|are|does|did)\b"#),!has(q,#"^\W*(?:who|what|which|how|when|where|is|are|does|did|tell|explain)\b"#) {return false}
        if own(q) {return false}
        // "What is my dog called" is in the chat, not in an encyclopedia.
        if followsUp,has(q.replacingOccurrences(of:#"(?i)\b(?:tell|show|give|remind) me\b|\bi (?:mean|meant)\b"#,with:"",options:.regularExpression),#"\b(?:i|im|my|mine|me|we|our)\b"#) {return false}
        // These are answered from the chat itself.
        if followsUp,has(q,#"\b(?:which|what|how many|all|both|none|any|sum|total) (?:one )?of (?:those|these|them|the (?:two|three|four|\d))\b|\b(?:first|second|third|last|other|former|latter) one\b|\bthose (?:two|three|four|\d)\b|\b(?:show|explain) (?:me )?(?:the |your )?(?:math|work|working|steps)\b|\bhow old will i\b"#) {return false}
        if followsUp && (refersBack(q) || words(q).count<=9) {return true}
        if has(body,#"^\W*(?:who|what)(?:['’]?s| is| are| was| were) (?!(?:i|me|my|mine|you|your|u|ur|we|our|up|good|new)\b)"#) {return true}
        // "James I" is a king, "should I" is the user.
        guard !has(body,#"\b(?:i'm|im|me|my|mine|you|your|u|ur|we|our)\b|\b(?:do|can|should|did|am|could|would|will|if|that|when|what|where|how|have|must|may) i\b|^i\b|\bi (?:am|was|have|had|do|did|can|want|need|think|get|got|will|know|feel|like|go|make|use|eat|be)\b"#) else{return false}
        return has(q,#"\b(?:who|whos|what|whats|which|when|where|wheres|whered|name|list|explain|how did|how (?:many|tall|long|old|big|far|much|high|deep|fast|large|heavy|hot|cold))\b|\b(?:first|last|only|capital|most|\w{2,}est|\d+(?:st|nd|rd|th))\b|^\W*(?:is|are|was|were|did|does|do|has|have)\b|^\W*(?:tell me about|describe)\b"#) || words(body).count<=4 && !refersBack(body)
    }

    /// Sums, puzzles, word questions and small talk are thinking, not facts. Notes only distract from them.
    nonisolated static func own(_ q:String)->Bool {
        // "Hmm surprised you got that one" is praise, not a question.
        if has(q,#"^\W*(?:hm+\W*|ok\W+|lol\W+)?(?:surprised|impressive|not bad|well done|bruh|damn|(?:nice|good|great) (?:bro|one|job|work|man|dude|try|stuff))\b"#),!has(q,#"\?|\b(?:who|what|whats|when|where|which|why|how)\b"#) {return true}
        if has(q,#"\bhow many (?:milli|centi|kilo|deci)?(?:grams?|gram|met(?:er|re)s?|lit(?:er|re)s?|kg|cm|mm|km|ml|inches|feet|yards|miles|ounces|pounds|cups|seconds|minutes|hours) (?:is|are|in|equals?|make)\b"#) {return true}
        return has(q,#"\b(?:what|whats|what['’]s) (?:is )?(?:the )?(?:time|date|day)(?: is it| it is)?(?: right)?(?: now| today)?\W*$|\bwhat (?:time|day|date|year) is it\b|^\W*(?:push|move|make|change|rename|cancel|add|remove|shorten|put|use|call|switch) (?:it|that|this|them)\b|\bif (?:today|tomorrow|yesterday|the day)\b|\bwhat day (?:comes|is it in|will it)\b|\b(?:hexadecimal|binary|octal|decimal|convert)\b(?! (?:search|star|tree))|\bhow many (?:letter )?\w['’]?s (?:are |r )?(?:there )?in\b|\b(?:plural|past tense|present tense|opposite|synonyms?|antonyms?) (?:of|for)\b|\b(?:another|\w+) word for\b|\bwhich is (?:right|correct)\b:?|\bpart of speech\b"#)
        || has(q,#"\b(?:probability|chance) of (?:rolling|getting|drawing|flipping)\b|\bprobability the\b|\bhow many (?:ways|orders)\b|\bin how many (?:ways|orders)\b|\bsquare root\b|\b(?:squared|cubed)\b|\bto the \w+ power\b|\bnext prime\b|\bperimeter of an? (?:square|rectangle|triangle)\b|\bdegrees (?:celsius|fahrenheit) (?:in|to)\b|\bkm/h\b|\bweighs? more\b|\bheavier, an?\b"#)
        || has(q,#"\b(?:one word|yes or no)(?: only)?\W*$|\bexactly (?:\w+) (?:words?|uses|things|items)\b|\bone word only\b|\bmean in (?:english|spanish|french|german)\b|\blist (?:them|all \w+) from\b|\bexactly how old\b|\breturn only\b|\btime complexity\b|\bgit (?:command|branch|commit)\b"#)
        || has(q,#"^\W*(?:hey|sup|yo|hello|hi|bye|goodbye|good ?(?:night|morning|evening)|never ?mind|lol|ugh|haha|wow|make me laugh|what'?s up|wanna|wassup|hru|gn|gm)\b(?! (?:who|what|whats|whos|when|where|which|how|is|are|did|does)\b)(?:\W+\w+){0,3}\W*$|\btell me (?:a joke|something)\b|\bsad for no reason\b|\byou'?re (?:really |so |very )?(?:helpful|cool|nice|funny)\b"#)
    }

    private func rows(_ sql:String,_ values:[String],_ read:(OpaquePointer)->Void) {
        var s:OpaquePointer?
        guard sqlite3_prepare_v2(db,sql,-1,&s,nil)==SQLITE_OK,let s else{return}
        defer{sqlite3_finalize(s)}
        for (i,v) in values.enumerated() {sqlite3_bind_text(s,Int32(i+1),v,-1,unsafeBitCast(-1,to:sqlite3_destructor_type.self))}
        while sqlite3_step(s)==SQLITE_ROW {read(s)}
    }
    private func links(_ id:Int64)->Double {
        var n=0.0
        rows("select links from page where id=\(id)",[]){n=sqlite3_column_double($0,0)}
        return n
    }
    private static func text(_ s:OpaquePointer,_ i:Int32)->String {sqlite3_column_text(s,i).map{String(cString:$0)} ?? ""}
    private func count(_ word:String)->Int {
        var n=0
        rows("select n from word where word=?",[word]){n=Int(sqlite3_column_int64($0,0))}
        return n
    }
    private func weight(_ word:String)->Double {
        if let w=weights[word] {return w}
        let w=log(1+480_000/(1+Double(count(word))));weights[word]=w
        return w
    }

    // MARK: Checking the reply
    /// Words to check a reply against. "1,250" and "1250" are the same number.
    nonisolated static func evidence(_ s:String)->[String] {words(s.replacingOccurrences(of:#"(\d),(\d{3})"#,with:"$1$2",options:.regularExpression))}
    // Spelled-out degrees and styles that a page shortens to BS or PhD.
    private static let titles=Set("bachelor bachelors master masters doctor doctorate science sciences arts degree philosophy business administration engineering laws president prime minister king queen english american irish swiss greek dutch french welsh danish swedish polish turkish spanish german italian russian chinese japanese british indian canadian mexican european asian african northern southern eastern western usa american mr mrs ms dr january february march april may june july august september october november december".split(separator:" ").map(String.init))
    /// Names and numbers with "four", "4" and "H₂O" written one way, to compare two answers.
    nonisolated static func same(_ t:String)->Set<String> {
        let small=["zero":"0","one":"1","two":"2","three":"3","four":"4","five":"5","six":"6","seven":"7","eight":"8","nine":"9","ten":"10","eleven":"11","twelve":"12"]
        return Set(evidence(t.applyingTransform(.toLatin,reverse:false)?.precomposedStringWithCompatibilityMapping ?? t).map{small[$0] ?? $0})
    }
    /// "Thornwick syndrome is a rare neurological condition" names nobody, so its plain words have to recur instead.
    nonisolated static func gist(_ question:String,_ answer:String)->Set<String> {
        let asked=Set(words(question))
        return Set(words(sentences(answer).first ?? answer).filter{$0.count>4 && !filler.contains($0) && !asked.contains($0) && !["known","called","typically","often","usually","considered","which","characterized","associated","commonly"].contains($0)})
    }
    /// The page named Travis Kelce beside Mahomes, and he became the wife. A relative needs a line that says so.
    nonisolated static func related(_ question:String,_ answer:String,_ notes:[String])->Bool {
        let kin:[(String,String)]=[(#"\b(?:wife|husband|spouse|married to|fianc[eé]e?)\b"#,#"\b(?:wife|husband|spouses?|married|marry|marriage|wed|wedding|proposed|engaged|fianc[eé]e?)\b"#),(#"\b(?:girlfriend|boyfriend|dating)\b"#,#"\b(?:girlfriend|boyfriend|dating|dated|relationship|partner|married|engaged|love interest)\b"#),(#"\b(?:brothers?|sisters?|siblings?)\b"#,#"\b(?:brothers?|sisters?|siblings?|relatives|twin)\b"#),(#"\b(?:mother|father|mom|dad|parents?)\b"#,#"\b(?:mother|father|parents?|son of|daughter of|born to|raised by)\b"#),(#"\b(?:sons?|daughters?|kids?|children)\b"#,#"\b(?:sons?|daughters?|child|children|father|mother|parents?)\b"#)]
        guard let line=kin.first(where:{has(question,$0.0)})?.1 else{return true}
        let names=Set(evidence(sentences(answer).first ?? answer)).subtracting(evidence(question)).subtracting(notes.first.map(evidence) ?? [])
        guard !names.isEmpty else{return true}
        return notes.flatMap{$0.components(separatedBy:" | ")}.flatMap(sentences).contains{has($0,line) && !names.isDisjoint(with:evidence($0))}
    }
    /// "What causes the seasons" is explained in many right ways, so two tellings need not match word for word.
    nonisolated static func explains(_ q:String)->Bool {has(q,#"^\W*(?:why|explain|how (?:do|does|did|can|is|are)|what (?:causes?|caused|makes)|(?:what|whats|what['’]s) (?:is |are )?the (?:difference|differences|cause|causes|effect|effects|purpose|theme|point)|what (?:does|do) .+ (?:mean|stand for))\b"#)}
    /// "Who painted the weeping cartographer" must not be answered from the page on the weeping fig.
    nonisolated static func partial(_ question:String,_ found:Found)->Bool {
        // "What is 69" must not be answered from every page with a 69 in its figures.
        let subject=telling(question)
        if !subject.isEmpty,subject.allSatisfy({$0.allSatisfy(\.isNumber)}) {return !found.notes.contains{n in !Set(words(n.source)).isDisjoint(with:subject)}}
        guard let m=question.range(of:#"(?i)(?<=^who )(?:wrote|painted|directed|invented|founded|composed|sang|sings|discovered|created|made|designed|coached|started) (?:the |a |an )?[^?.,]+"#,options:.regularExpression) else{return false}
        let part=telling(String(question[m])).dropFirst().map{found.fixes[$0] ?? $0}
        guard part.count>1 else{return false}
        return !found.notes.contains{n in let all=Set(words(n.source+" "+n.text));return part.allSatisfy{w in all.contains{$0==w || $0==w+"s" || $0+"s"==w || $0.hasPrefix(w)}}}
    }
    /// What an unconfirmed answer rests on: its names and dates, or its number after "how many".
    nonisolated static func claims(_ question:String,_ answer:String,_ known:Set<String>)->[String] {
        let first=sentences(answer).first ?? answer,odd=unsupported(first,known).flatMap(evidence).filter{!["university","college","school","high","institute","academy","city","county","state","company"].contains($0)}
        return !odd.isEmpty || !has(question,#"\bhow (?:many|much|old)\b"#) ? odd:evidence(first).filter{$0.allSatisfy(\.isNumber) || ["zero","one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve"].contains($0)}
    }
    /// The question without the chat around it: "not bad kid, do you know where Justin Bieber went to school", and "how many mvps?" about the person just discussed.
    nonisolated static func plainly(_ q:String,followsUp:Bool)->String {
        // Quick typing: "who much doe smcgregor weigh", "geist about X".
        var q=q.replacingOccurrences(of:#"(?i)\bwho (?=much\b|many\b)"#,with:"how ",options:.regularExpression).replacingOccurrences(of:#"(?i)\bdoe s(?=\w{3})"#,with:"does ",options:.regularExpression).replacingOccurrences(of:#"(?i)^\W*(?:geist|gist|jist) (?:about|of|on) "#,with:"tell me about ",options:.regularExpression)
        // "Good goy, what is a goy" was read as a show called Good God.
        q=q.replacingOccurrences(of:#"(?i)^\W*(?:nice|good|great|cool|not bad|ok|okay|hm+|lol|lmao|wow|bro|thanks|thank you|yo|hey|damn|dang|impressive|alright|aight|interesting|bruh|man|dude|yeah|yes|no|nah|sweet|awesome|perfect)\b[^?]{0,45}?[,.!]+\s*(?:(?:and|so|but|now) )?(?=(?:who|whos|what|whats|where|when|which|why|how|tell me)\b)"#,with:"",options:.regularExpression)
        q=q.replacingOccurrences(of:#"(?i)^.{0,60}?\b(?:(?:do|did) (?:you|u|ya) (?:even |happen to )?know|(?:can|could) (?:you|u) tell me|tell me)\s+(?=(?:who|what|where|when|which|why|how)\b)"#,with:"",options:.regularExpression)
        q=q.replacingOccurrences(of:#"(?i)\bhow many times (?:has|have|did) (.{2,40}?) (?:won|win) (?:the |an? )?((?:super ?bowl|world cup|world series|stanley cup|ballon d['’]?or|wimbledon|oscar|grammy|heisman))\b"#,with:"how many $2s has $1 won",options:.regularExpression)
        // "What is a river" opened the film A River Runs Through It.
        q=q.replacingOccurrences(of:#"(?i)^(\W*(?:(?:what|whats|what['’]s)(?: is| are| was)?|define|explain|(?:what does|how does|how do)) )an? (?=[\p{L}-]+(?: [\p{L}-]+)?(?: do| work| mean| called)?\W*$)"#,with:"$1",options:.regularExpression)
        // Nobody asking about "the 13th amendment" means Sri Lanka's.
        q=q.replacingOccurrences(of:#"(?i)\b(\d{1,2}(?:st|nd|rd|th)|first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|thirteenth|fourteenth|fifteenth|nineteenth) amendment\b(?! (?:to|of|in)\b)"#,with:"$1 amendment to the united states constitution",options:.regularExpression)
        if followsUp {q=q.replacingOccurrences(of:#"(?i)^(\W*(?:and |ok |so |what about )*how many (?:[\w'’]+ ){0,2}?(?:rings|championships|titles|super ?bowls?|world cups?|grand slams?|ballon d['’]?ors?|gold medals?|majors?|mvps?|oscars?|grammys?|emmys?))(?=\W*$|[?.,])"#,with:"$1 have they won",options:.regularExpression)}
        return q
    }
    /// Names and numbers in one sentence that the pages, the question and the chat never mention.
    nonisolated static func unsupported(_ sentence:String,_ known:Set<String>)->[String] {
        let list=sentence.replacingOccurrences(of:#"(\d),(\d{3})"#,with:"$1$2",options:.regularExpression).split{!$0.isLetter && !$0.isNumber}
        var stems:Set<String>?
        return list.enumerated().compactMap{i,t in
            let w=words(String(t)).first ?? ""
            if w.isEmpty || known.contains(w) {return nil}
            if t.contains(where:\.isNumber) {
                let n=w.filter(\.isNumber)
                return known.contains(n) || (n.count==1 && w.count==1) ? nil:String(t)
            }
            guard i>0,t.count>2,t.first!.isUppercase,!filler.contains(w),!titles.contains(w) else{return nil}
            // "Guatemalan" is supported by "Guatemala".
            if stems==nil {stems=Set(known.flatMap{[String($0.prefix(3)),String($0.prefix(4))]})}
            return w.count>5 && stems!.contains(String(w.prefix(4))) || known.contains(w+"s") || known.contains(String(w.dropLast())) ? nil:String(t)
        }
    }
    /// Drops later sentences with details found nowhere, and owns up when the main answer is one.
    nonisolated static func checked(_ text:String,_ known:Set<String>,done:Bool)->String {
        // Steps, code and drawings are not a string of facts.
        if text.contains("\n1.") || text.hasPrefix("1.") || text.contains("```") || text.contains("[[") {return text}
        var parts=[String](),out="",doubt=false
        text.enumerateSubstrings(in:text.startIndex...,options:.bySentences){_,_,whole,_ in
            // "Dwight D." and "the U.S." do not end a sentence.
            if let last=parts.last,has(last,#"(?:\b\p{Lu}|\b(?:Dr|Mr|Mrs|Ms|St|Jr|Sr|vs|Inc|Co|Ltd|No|Mt|Gen|Sen|Gov|Rep|Lt|Col|approx|c))\.[*_]*\s*$"#) {parts[parts.count-1]+=text[whole]}
            else {parts.append(String(text[whole]))}
        }
        for (i,s) in parts.enumerated() {
            if i==0 {doubt = !unsupported(s,known).isEmpty}
            // A half-written sentence waits, so nothing shows and then vanishes.
            else if (i==parts.count-1 && !done) || !unsupported(s,known).isEmpty {continue}
            out+=s
        }
        out=out.trimmingCharacters(in:.whitespacesAndNewlines)
        return done && doubt && out.range(of:"(?i)not (?:sure|certain)|don['’]t (?:know|have)",options:.regularExpression)==nil ? out+" I couldn’t confirm that in my reference, so it’s worth double-checking.":out
    }

    /// A count given in reply to "how many" must be in a line about that thing. Ronaldo's page never gave a World Cup total, so it made one up.
    nonisolated static func counted(_ question:String,_ answer:String,_ notes:[String])->Bool {
        let asked=words(question)
        guard let at=asked.firstIndex(of:"many"),at>0,asked[at-1]=="how",let thing=asked.dropFirst(at+1).first(where:{!filler.contains($0)}) else{return true}
        let names=["zero","one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve"]
        func numbers(_ s:String)->Set<String> {Set(evidence(s.replacingOccurrences(of:#"(?i)\bonce\b"#,with:"one",options:.regularExpression).replacingOccurrences(of:#"(?i)\btwice\b"#,with:"two",options:.regularExpression)).compactMap{w in names.firstIndex(of:w).map(String.init) ?? (w.allSatisfy(\.isNumber) ? w:nil)})}
        let said=numbers(String(answer.prefix(220))).filter{!($0.count==4 && ($0.hasPrefix("19") || $0.hasPrefix("20")))}
        // A ring is a championship, and "world" alone is not a World Cup.
        let stem=["rings":"champion","ring":"champion","mvps":"mvp","people":has(question,#"\blives?\b|\bliving\b"#) ? "popul":"peop"][thing] ?? String(thing.prefix(max(4,thing.count-2)))
        // For titles won, the number has to go with the title: "one of the best at the World Cup" is not one World Cup.
        if let title=titles(question) {
            let first=sentences(answer).first ?? answer
            if said.isEmpty || has(first,#"\b(?:not|never|no|none|zero|without|hasn['’]t|haven['’]t)\b"#) {return true}
            let name=honour(title)
            let spelled=said.flatMap{n in [n]+(Int(n).flatMap{names.indices.contains($0) ? [names[$0]]:nil} ?? [])}.joined(separator:"|")
            // "5× NBA champion", "22 major titles", "won three World Cup tournaments".
            let counts="\\b(?:"+spelled+")(?:×|x|-time)?\\W+(?:[\\w’'-]+ ){0,3}"+name
            // One is often given only as the year: "Super Bowl champion (XLIV)", "win the World Cup".
            let once=name+#"(?: champion)?s? \((?:\d{4}|[XVIL]+)\)|\b"#+name+#" (?:win|victory|triumph|winner)\b|\b(?:won|win|winning|wins) (?:the |his |her |their |its |a |an |first |only |\d{4} |nba |fifa ){0,4}"#+name
            return notes.contains{has($0,counts) || has($0,"^(?:"+name+")s?(?: won| titles)?: (?:"+spelled+")\\b") || said.contains("1") && has($0,once)}
        }
        return said.isEmpty || notes.contains{n in !numbers(n).isDisjoint(with:said) && words(n).contains{$0.hasPrefix(stem)}}
    }

    /// "How many did he make it to" leaves out the thing counted, so take it from the question before.
    nonisolated static func elided(_ question:String,_ before:String?)->String {
        if let before,let gap=question.range(of:#"(?i)\bhow many(?= (?:did|does|do|has|have|had|was|were|is|are|will)\b)"#,options:.regularExpression) {
            let thing=titles(before).map{$0.replacingOccurrences(of:#"(?i) (?:titles|wins|awards|rings)$"#,with:"",options:.regularExpression)} ?? before.range(of:#"(?i)(?<=how many )(?!(?:did|does|do|has|have|had|was|were|is|are|will|of)\b)[\w'’-]+"#,options:.regularExpression).map{String(before[$0])}
            if let thing {return question.replacingCharacters(in:gap,with:"how many "+thing)}
        }
        return question
    }
    /// "I meant Ronaldo" and "what about Pelé" still ask how many World Cups, as the message before did.
    nonisolated static func counting(_ question:String,_ before:String?)->String {
        guard titles(question)==nil,let before,titles(before) != nil,question.count<60,has(question,#"^\W*(?:(?:no|nah|sorry|oh|and|ok|but)\W+)*(?:i me[a]?nt?|what about|wat about|how about|hbu|and)\b"#) else{return question}
        return before
    }
    /// How pages write a title people ask about: rings are championships, and Slams are also called majors.
    nonisolated static func honour(_ title:String)->String {
        let t=title.lowercased()
        return t.contains("slam") || t.contains("major") ? #"(?:grand slam|major)"#:t.contains("bowl") ? "super bowl":t.contains("cup") ? (t.contains("stanley") ? "stanley cup":"world cup"):t.contains("series") ? "world series":t.contains("ballon") ? "ballons? d['’]?or":t.contains("medal") ? "gold(?: medal)?":t.contains("mvp") ? "(?:mvp|most valuable player)":t.contains("oscar") ? "(?:oscar|academy award)":t.contains("grammy") ? "grammy":t.contains("emmy") ? "emmy":t.contains("wimbledon") ? "wimbledon":t.contains("heisman") ? "heisman":t.contains("pulitzer") ? "pulitzer":t.contains("nobel") ? "nobel":#"(?:nba |wnba |nfl |super bowl |world series |stanley cup )(?:champion|ring|title)"#
    }
    /// The lines of a page that count the title asked about, so the model reads the total instead of guessing it.
    nonisolated static func tally(_ question:String,_ lines:[String])->[String] {
        guard let title=titles(question) else{return []}
        // "How many World Cups did he make it to" needs the lines about playing in them.
        if !has(question,#"\b(?:won|win|have|has|got)\b"#) {return Array(lines.filter{has($0,#"\b(?:19|20)\d\d [^.;]{0,30}"#+honour(title)) || has($0,#"\b(?:first|second|third|fourth|fifth|sixth|\d+(?:st|nd|rd|th)|one|two|three|four|five|six|seven|consecutive|appear\w*) [^.;]{0,30}"#+honour(title))}.prefix(8).map{String($0.prefix(220))})}
        // "The first to score at five World Cups" is not winning five.
        let count=#"(?<!\bat )(?<!\bin )(?<!\bto )(?<!\bacross )(?<!\bfor )\b(?:\d{1,2}|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)(?:×|x|-time)?\W+(?:[\w’'-]+ ){0,3}"#+honour(title)
        let once=honour(title)+#"(?: champion)?s? \((?:\d{4}|[XVIL]+)|\b(?:won|win|winning) (?:the |his |her |a |\d{4} |fifa ){0,3}"#+honour(title)
        let listed="^(?:"+honour(title)+#")s?(?: won| titles| best)?:.*\d"#
        return Array(lines.filter{has($0,count) || has($0,once) || has($0,listed)}.prefix(2).map{String($0.prefix(400))})
    }
    /// A long page with no line about winning the title asked about. Then the count is zero, not a guess.
    nonisolated static func none(_ question:String,_ lines:[String])->Bool {
        guard let title=titles(question),has(question,#"\b(?:won|win|have|has|got)\W*$"#),lines.count>40,lines.contains(where:{$0.hasPrefix("birth date") || $0.hasPrefix("birth place")}) else{return false}
        let name=honour(title),won=#"\b(?:won|win|wins|winning|winners?|champions?|championships?|titles?|victory|victories|triumph|trophy|medal(?:s|ist)?|received|receiving|recipient|earned|earning|awarded|accolades|awards include)\b"#
        // Playing at one, never winning one, and the club or youth version are not winning it.
        let other="(?i)club world cup|\\b(?:award|golden \\w+|boot|scorer|mvp)\\b[^.;]*?"+name+"|u-?\\d+ world cup|\\b(?:never|without|not)\\b[^.;]*?"+name+"|(?<!victory |win |triumph |title |glory )\\b(?:at|during) the (?:[\\w’'-]+ ){0,3}?"+name+"|(?:received|earned|receiving|earning)[^.;]*?nominat[^.;]*|"+name+"s? nominat\\w*|\\bappear[^.;]*?"+name+"|"+name+" (?:appearance|qualif)\\w*"
        let rest=lines.map{$0.replacingOccurrences(of:other,with:"",options:.regularExpression)}
        return tally(question,rest).isEmpty && !rest.contains{l in
            has(l,"^(?:highlights|titles|honou?rs|medaltemplates):.*"+name) || has(l,#"\bworld champions?\b"#) && has(title,"world cup") || has(l,name+#"[ -](?:winning|triumph|glory|victory|success)"#) || has(l,#"\b(?:lifted?|clinch\w*|secur\w*|captur\w*|victorious)\b[^.;]{0,90}"#+name) ||
            has(l,won+#"(?:[ ,]+[\w’'–-]+){0,12}?[ ,]+"#+name) || has(l,name+#"s?(?:[ ,]+[\w’'–-]+){0,3}?[ ,]+"#+won) || has(l,#"\b\d{1,2}(?:×|x|-time)?[ -](?:[\w’'-]+ ){0,2}"#+name)
        }
    }
    /// "How many rings has Allen Iverson won" got "one". When no line about it backs the number, say that none is listed.
    nonisolated static func titles(_ question:String)->String? {
        guard has(question,#"\bhow many\b.*\b(?:won|win|has|have|does|did|got)\b"#),let r=question.range(of:#"(?i)(?<=how many )(?:nba |nfl |olympic |career )*(?:rings|championships|titles|(?:super ?bowls?|world cups?|world series|grand slams?|stanley cups?|ballon d['’]?ors?|(?:olympic )?gold medals?|majors?|mvps?|oscars?|grammys?|emmys?|wimbledons?|heismans?|pulitzers?|nobel prizes?)(?: titles| wins| awards| rings| trophies)?)"#,options:.regularExpression) else{return nil}
        return String(question[r])
    }
    /// "How old is she" is a sum, and the model gets it wrong. Works out the age from a birth date in the notes.
    nonisolated static func age(_ question:String,_ notes:[String],now:Date=Date())->String? {
        guard has(question,#"\bhow old (?:is|r|are)\b|\bage\b"#),let lead=notes.first,!has(lead,#"\bdied\b|\d{4}\)? ?[–-] ?(?:\d{1,2} )?\w* ?\d{1,2},? ?\d{4}"#),
              let r=lead.range(of:#"born [^()]{0,40}?((?:\d{1,2} )?(?:January|February|March|April|May|June|July|August|September|October|November|December)(?: \d{1,2},)? \d{4})"#,options:.regularExpression),
              let d=String(lead[r]).range(of:#"(?:\d{1,2} )?(?:January|February|March|April|May|June|July|August|September|October|November|December)(?: \d{1,2},)? \d{4}"#,options:.regularExpression) else{return nil}
        let date=String(String(lead[r])[d]),f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX")
        for style in ["MMMM d, yyyy","d MMMM yyyy"] {
            f.dateFormat=style
            if let born=f.date(from:date),let n=Calendar(identifier:.gregorian).dateComponents([.year],from:born,to:now).year,(0..<120).contains(n) {return "\(n) years old today (born \(date))"}
        }
        return nil
    }
    /// Every line of a page, to check a count the short notes left out.
    func lines(_ title:String)->[String] {
        var id:Int64?
        rows("select id from name join page on id=page where name=? and title=? limit 1",[Self.words(title).joined(separator:" "),title]){id=sqlite3_column_int64($0,0)}
        return id.map(read)?.flatMap{$0.kind == .fact ? $0.body.components(separatedBy:" | "):Self.sentences($0.body)} ?? []
    }
    /// Before doubting "Sandra Day O'Connor", reads the page of each name in the answer. One that covers the question and every detail settles it.
    /// Counts from memory hold for ordinary things, like bones, and not for named ones: Texas "borders eight states".
    func ordinary(_ question:String)->Bool {
        Self.telling(question).allSatisfy{w in
            var page:Int64?
            for form in [w,String(w.dropLast())] where page==nil {rows("select page from name where name=? order by page limit 1",[form]){page=sqlite3_column_int64($0,0)}}
            guard let page else{return true}
            let stem=NSRegularExpression.escapedPattern(for:String(w.dropLast()))
            return read(page).contains{$0.body.range(of:"[a-z,] "+stem,options:.regularExpression) != nil}
        }
    }
    func vouched(_ question:String,_ answer:String,_ known:Set<String>)->Bool {
        let asks=Self.telling(question)
        var first=""
        answer.enumerateSubstrings(in:answer.startIndex...,options:.bySentences){s,_,_,stop in first+=s ?? "";stop=first.count>25}
        guard asks.count>1 else{return false}
        let pattern=#"\p{Lu}[\p{L}'’.-]*(?: (?:(?:of|the|de|van|von|da|al) )?\p{Lu}[\p{L}'’.-]*)*"#
        var rest=first[...]
        while let r=rest.range(of:pattern,options:.regularExpression) {
            let name=Self.words(String(rest[r]).replacingOccurrences(of:#"['’]s\b"#,with:"",options:.regularExpression)).joined(separator:" ")
            rest=rest[r.upperBound...]
            guard name.count>3 else{continue}
            var pages=[Int64]()
            rows("select page from name where name=? limit 3",[name]){pages.append(sqlite3_column_int64($0,0))}
            for id in pages {
                let page=Set(Self.evidence(read(id).map{$0.title+" "+$0.body}.joined(separator:" ")))
                let stems=Set(page.map{String($0.prefix(5))})
                let covered=asks.filter{page.contains($0) || $0.count>5 && stems.contains(String($0.prefix(5)))}.count
                let share=Double(covered)/Double(asks.count)
                if share>=0.75 && Self.unsupported(first,known.union(page)).isEmpty || share>=0.5 && Self.unsupported(first,page).isEmpty {return true}
            }
        }
        return false
    }

    // MARK: Spelling
    /// One typo, or two in a long word. Swapped neighbours count as one.
    static func distance(_ a:[UInt8],_ b:[UInt8],limit:Int)->Int {
        if abs(a.count-b.count)>limit {return limit+1}
        var older=[Int](),old=Array(0...b.count)
        for i in 1...a.count {
            var row=[i]+[Int](repeating:0,count:b.count),low=i
            for j in 1...b.count {
                var v=min(old[j]+1,row[j-1]+1,old[j-1]+(a[i-1]==b[j-1] ? 0:1))
                if i>1,j>1,a[i-1]==b[j-2],a[i-2]==b[j-1] {v=min(v,older[j-2]+1)}
                row[j]=v;low=min(low,v)
            }
            if low>limit {return limit+1}
            older=old;old=row
        }
        return old[b.count]
    }
    /// Which letters a word has. Two words with many different letters cannot be one typo apart.
    private static func letters(_ w:[UInt8])->UInt32 {w.reduce(0){$0 | (1<<(UInt32($1)&31))}}
    private func repairs(_ word:String,inName:Bool=false)->[String] {
        let w=Array(word.utf8)
        guard w.count>3,w.allSatisfy({$0>=97 && $0<=122}) else{return []}
        let known=count(word)
        guard known<(inName ? 20_000:4) else{return []}
        if shelves.isEmpty {
            shelves=[Shelf](repeating:Shelf(),count:24)
            rows("select word,n from word",[]){
                let w=Array(Self.text($0,0).utf8)
                guard w.count<24 else{return}
                shelves[w.count].bytes+=w
                shelves[w.count].counts.append(Int32(clamping:sqlite3_column_int64($0,1)))
                shelves[w.count].letters.append(Self.letters(w))
            }
        }
        let limit=w.count>=(inName ? 8:10) ? 2:1,keep=inName ? 40:6,mask=Self.letters(w)
        var best=[(score:Double,word:[UInt8])]()
        for n in max(3,w.count-limit)...min(23,w.count+limit) {
            let shelf=shelves[n]
            for k in shelf.counts.indices where (mask^shelf.letters[k]).nonzeroBitCount<=limit*2 && (known==0 || inName || Int(shelf.counts[k])>known*8+5) {
                let c=(word:Array(shelf.bytes[k*n..<k*n+n]),count:Int(shelf.counts[k]))
                let d=Self.distance(w,c.word,limit:limit)
                if d>limit || d==0 {continue}
                // A wrong first letter is rarer than a slip in the middle, and letters are dropped more often than added.
                let score=log(Double(c.count))-Double(d)*5-(w[0]==c.word[0] ? 0:1.5)-(n<w.count && known==0 ? 1.5:0)
                if best.count<keep || score>best[keep-1].score {best.append((score,c.word));best.sort{$0.score>$1.score};best=Array(best.prefix(keep))}
            }
        }
        return best.map{String(decoding:$0.word,as:UTF8.self)}
    }

    /// A name found nowhere in a million pages is one the model would only make up a life for.
    func unknown(_ question:String,_ found:Found)->String? {
        guard db != nil,found.notes.isEmpty || Self.partial(question,found) else{return nil}
        // A title or term whose words never meet on any page, such as "thornwick syndrome". It gave a fake painting to David Hockney every time it was asked.
        let term=#"(?i)^\W*(?:who (?:wrote|painted|directed|invented|founded|composed|sang|sings|discovered|created|made|designed|coached|started)|(?:what|whats|what's|what’s)(?: is| was| are| were)?) ((?:the |a |an )?(?:[\p{L}'’-]+ ?){2,6})(?: (?:in|of) \d{3,4})?$"#
        let bare=question.replacingOccurrences(of:#"[?!.,]+\s*$"#,with:"",options:.regularExpression)
        if bare.range(of:term,options:.regularExpression) != nil {
            let part=bare.replacingOccurrences(of:term,with:"$1",options:.regularExpression).trimmingCharacters(in:.whitespaces),list=Self.telling(part)
            if (2...4).contains(list.count),!Self.has(part,#"\b(?:my|your|ur|our|you|me|i|this|that|these|those|it|he|she|they|does|do|did|is|are|if|when|to|most|\p{L}{3,}est)\b"#) {
                var met=false
                rows("select rowid from find where find match ? limit 1",[list.map{"\""+$0+"\""}.joined(separator:" AND ")]){_ in met=true}
                if !met {return part.replacingOccurrences(of:"(?i)^(?:the|a|an) ",with:"",options:.regularExpression)}
            }
        }
        let words=Self.words(question)
        func rare(_ i:Int)->Bool {words.indices.contains(i) && !Self.filler.contains(words[i]) && !Self.asked.contains(words[i]) && count(words[i])<3000}
        func odd(_ i:Int)->Bool {
            let w=words[i]
            guard w.count>3,!Self.filler.contains(w),!Self.asked.contains(w),w.allSatisfy(\.isLetter),count(w)<3 else{return false}
            guard let fix=found.fixes[w] else{return true}
            // One letter off an ordinary word is a typo. Next to another unusual word it is a name.
            return count(fix)<1500 && (Self.distance(Array(w.utf8),Array(fix.utf8),limit:2)>1 || rare(i-1) || rare(i+1))
        }
        // Quote the name as typed, with the words around it: "the lanterns of quillmoor".
        let typed=question.replacingOccurrences(of:#"[?!.,]+\s*$"#,with:"",options:.regularExpression)
        for p in [#"(?i)^\W*(?:who(?:s|['’]s| is| are| was| were)) ((?!the\b)[\p{L}'’-]+(?: [\p{L}'’-]+){1,2})(?: known for| famous for| from)?$"#,
                  #"(?i)\b(?:was|is|did|does) ([\p{L}'’-]+ [\p{L}'’-]+) (?:born|die|died|go to|grow up|known for|famous for|from|live|do|play for|married)\b"#,#"(?i)\bhow old (?:is|was) ([\p{L}'’-]+ [\p{L}'’-]+)$"#] {
            guard let m=typed.range(of:p,options:.regularExpression) else{continue}
            let part=String(typed[m]).replacingOccurrences(of:p,with:"$1",options:.regularExpression),list=Self.words(part)
            if list.allSatisfy({!Self.filler.contains($0) && !Self.common.contains($0) && !Self.asked.contains($0) && !["girlfriend","boyfriend","brother","sister","son","daughter","mom","dad","mother","father"].contains($0) && !$0.hasSuffix("est")}),list.count==2 || list.contains(where:{count($0)<3000}) {return part}
        }
        // "Rule 41" names something by number, and no page has it. Numbers in the user's own work are not names.
        if let m=typed.range(of:#"(?i)(?<=^what is |^whats |^what's |^what’s )(?!(?:question|problem|part|page|exercise|step|number|chapter|figure|grade|type|day|level|section|option|about|plus|times|over|minus|in|to|of|the|a)\b)[\p{L}]{3,} \d{1,4}$"#,options:.regularExpression) {return String(typed[m])}
        // "The band Copper Sparrowhawk": ordinary words, but no such band anywhere.
        let kind=#"(?i)\b(?:band|rapper|singer|novel|book|film|movie|song|album|video game|tv show|company|author|restaurant|cafe|village|(?:battle|war|treaty|siege) of)(?: called| named| titled)? ((?:the )?[\p{L}'’-]+(?: [\p{L}'’-]+){1,4}?)(?= (?:break|broke|come|came|release|released|win|won|end|ended|start|started|begin|made|by|about|founded|formed|from|located|written|open|opened|between|in|about|and|get|do|play)\b|$)"#
        if let m=typed.range(of:kind,options:.regularExpression) {
            let part=String(typed[m]).replacingOccurrences(of:kind,with:"$1",options:.regularExpression),list=Self.words(part).filter{!Self.filler.contains($0)}
            if list.count>1,list.contains(where:{count($0)<3000}),!Self.has(part,#"^(?:is|are|was|were|did|does|that|which|who|has|with)\b"#) {return part}
        }
        guard let k=words.indices.first(where:odd) else{return nil}
        // Keep neighbours that are part of the name.
        var a=k,b=k
        while rare(a-1) {a-=1}
        while rare(b+1) {b+=1}
        return words[a...b].joined(separator:" ")
    }

    /// "Walt Pinkman" is nobody, but Jesse Pinkman is close. The model blended the two into one character.
    func mistaken(_ question:String,_ found:Found)->(name:String,page:String)? {
        guard let first=found.notes.first,let r=question.range(of:#"(?i)(?<=^who is |^who was |^whos |^who's |^who’s )[\p{L}'’-]+ [\p{L}'’-]+(?=\W*$)"#,options:.regularExpression) else{return nil}
        let page=String(first.source.dropFirst(Self.source.count)),name=String(question[r]),w=Self.words(name),t=Self.words(page.replacingOccurrences(of:#" *\(.*\)"#,with:"",options:.regularExpression))
        guard w.count==2,t.count>1,t.last==w[1],found.fixes.isEmpty,!w.contains(where:{Self.filler.contains($0) || Self.asked.contains($0) || Self.common.contains($0) || Self.plainWords.contains($0)}),count(w[0])<20_000 else{return nil}
        var real=false
        rows("select 1 from name where name=? limit 1",[w.joined(separator:" ")]){_ in real=true}
        let known=Self.words(first.text)
        return real || known.contains{$0.hasPrefix(w[0].prefix(3))} || t.contains{$0.hasPrefix(w[0].prefix(3))} ? nil:(name,page)
    }
    /// Every word is an ordinary one, so there is no unfamiliar name for the model to invent a story about.
    func everyday(_ q:String)->Bool {
        q.range(of:#"\S \p{Lu}\p{Ll}"#,options:.regularExpression)==nil && Self.telling(q).allSatisfy{count($0)>=1500 || count(String($0.dropLast()))>=1500}
    }
    /// "Township 2, Washington County, Nebraska" is not worded as a question, but it is a page.
    func isPage(_ q:String)->Bool {
        // "Im so tired" is a feeling before it is a Beatles song.
        if Self.own(q) {return false}
        if Self.has(q,#"^\W*(?:i|im|i['’]m|ive|i['’]ve|ill|we|lets|you|u|ur|youre|thanks|thank|thx|please|help|good|hello|hi|hey|lol|wow|nice|cool)\b"#) {return false}
        var yes=false
        func look(_ w:[String]) {rows("select 1 from name where name=? limit 1",[w.joined(separator:" ")]){_ in yes=true}}
        let w=Self.words(q)
        if (2...10).contains(w.count) {look(w)}
        // "Who created All My Children" has "my" in it, but is not about the user.
        let inner=q.replacingOccurrences(of:#"(?i)^\W*(?:who(?:['’]?s| is| was)? (?:created|wrote|directed|made|sang|sings|published|composed|produced|in|starred in|stars in)|when (?:did|was)|what (?:genre|year|kind of \w+) (?:is|was)|what(?:['’]?s| is| was)|who(?:['’]?s| is)|where (?:is|was)|tell me about) "#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"(?i) (?:come out|released|made|written|about|from|founded|published|set)\W*$"#,with:"",options:.regularExpression)
        if !yes,inner.count<q.count {let w=Self.words(inner);if (3...10).contains(w.count) {look(w)}}
        return yes
    }

    // MARK: Finding facts
    private static func sentences(_ body:String)->[String] {
        var out=[String](),now=[UInt8]()
        let b=Array(body.utf8)
        for (i,c) in b.enumerated() {
            let end=c==32 && i>1 && i+1<b.count && [33,46,63].contains(b[i-1]) && (65...90).contains(b[i+1]) && !(65...90).contains(b[i-2])
            if c==10 || end {out.append(String(decoding:now,as:UTF8.self));now=[]} else {now.append(c)}
        }
        return (out+[String(decoding:now,as:UTF8.self)]).filter{$0.utf8.count>15}
    }
    private enum Kind {case lead,fact,more}
    private struct Part {let title:String,kind:Kind,body:String,links:Double;var lead:Bool {kind == .lead}}
    private var opened=[Int64:[Substring]]()
    /// Pages are packed together in compressed blocks, so one lookup opens a few of them.
    private func read(_ id:Int64)->[Part] {
        var title="",links=0.0,block=Int64(0),at=0
        rows("select title,links,block,at from page where id=\(id)",[]){title=Self.text($0,0);links=sqlite3_column_double($0,1);block=sqlite3_column_int64($0,2);at=Int(sqlite3_column_int64($0,3))}
        if opened[block]==nil {
            if opened.count>24 {opened.removeAll()}
            var out=[UInt8](repeating:0,count:400_000)
            rows("select data from block where id=\(block)",[]){s in
                guard let bytes=sqlite3_column_blob(s,0) else{return}
                let n=compression_decode_buffer(&out,out.count,bytes.assumingMemoryBound(to:UInt8.self),Int(sqlite3_column_bytes(s,0)),nil,COMPRESSION_LZMA)
                opened[block]=String(decoding:out[..<n],as:UTF8.self).split(separator:"\0",omittingEmptySubsequences:false)
            }
        }
        guard let pages=opened[block],pages.indices.contains(at) else{return []}
        let text=pages[at].split(separator:"\u{1}",omittingEmptySubsequences:false).map(String.init)
        guard text.count==3 else{return []}
        var parts=[Part(title:title,kind:.lead,body:text[0],links:links)]
        if !text[1].isEmpty {parts.append(Part(title:title,kind:.fact,body:text[1],links:links))}
        for line in text[2].split(separator:"\n") {parts.append(Part(title:title,kind:.more,body:String(line),links:links))}
        return parts
    }

    /// `topic` is the page the last answer used and `before` the question it answered, for follow-ups such as "where did he go to school".
    func find(_ question:String,topic:String?=nil,before:String?=nil,said:String?=nil,limit:Int=1800)->Found {
        // "ur wrong" is about the last question, so look up the same facts again.
        if Self.doubts(question),let before {return find(before,topic:Self.refersBack(before) ? topic:nil,limit:limit)}
        guard db != nil else{return Found()}
        // One search for "a virus and a bacteria" found a page on antibodies. Read up on each side.
        if let m=question.range(of:#"(?i)(?<=\bbetween )[^?.!,]{2,40}? and [^?.!,]{2,40}(?=\W*$)"#,options:.regularExpression),Self.has(question,#"\b(?:difference|differences|compare|comparison)\b"#) {
            let sides=String(question[m]).components(separatedBy:" and ").map{$0.replacingOccurrences(of:"(?i)^(?:a|an|the) ",with:"",options:.regularExpression)}
            if sides.count==2 {
                var one=find("what is "+sides[0],limit:limit/2),two=find("what is "+sides[1],limit:limit/2)
                // Without both, its own knowledge compares better than half the facts.
                for (side,f) in [(sides[0],one),(sides[1],two)] where !f.notes.prefix(1).contains(where:{n in !Set(Self.telling(side)).isDisjoint(with:Self.words(String(n.source.dropFirst(Self.source.count))+" "+n.text))}) {one.notes=[];two.notes=[]}
                one.notes=one.notes.isEmpty ? []:Array(one.notes.prefix(4)+two.notes.prefix(4))
                one.evidence.formUnion(two.evidence)
                return one
            }
        }
        // "Who is Taylor Swift and where was she born" is two questions. Read up on each.
        if let cut=question.range(of:#"(?i)(?:\?+[\s,]*(?:and |so |also )*|,? and )(?=(?:who|whos|what|whats|when|where|wheres|why|how)\b \S+ \S+)"#,options:.regularExpression) {
            let a=String(question[..<cut.lowerBound]),b=String(question[cut.upperBound...])
            if Self.words(a).count>2 {
                var one=find(a,topic:topic,before:before,said:said,limit:limit*3/5)
                if Self.partial(a,one) {one.notes=[]}
                let page=one.notes.first.map{String($0.source.dropFirst(Self.source.count))} ?? one.about
                let two=find(b,topic:page ?? topic,before:a,limit:limit*2/5)
                one.notes+=two.notes.filter{n in !one.notes.contains{$0.text==n.text}}
                one.fixes.merge(two.fixes){x,_ in x};one.evidence.formUnion(two.evidence)
                return one
            }
        }
        var found=Found(),topic=topic
        let back=Self.refersBack(question)
        func isName(_ words:ArraySlice<String>)->Bool {
            var yes=false
            rows("select 1 from name where name=? limit 1",[words.joined(separator:" ")]){_ in yes=true}
            return yes
        }
        /// A page whose whole name is one slip away: "Sporing Kansas City". Mending word by word makes that "spring".
        func whole(_ list:[String])->[String]? {
            func plain(_ w:String)->Bool {Self.filler.contains(w) || Self.plainWords.contains(w) || Self.asked.contains(w) || Self.common.contains(w) || Self.similar[w] != nil}
            if Self.has(list.joined(separator:" "),#"\bstands? for\b"#) {return nil}
            guard let a=list.firstIndex(where:{!plain($0)}),let b=list.lastIndex(where:{!plain($0)}) else{return nil}
            // "Capital of Frnace": one rare word that is no page, far rarer than its neighbour.
            if a==b,!isName(list[a...a]),(4...1400).contains(count(list[a])),let better=repairs(list[a],inName:true).first,count(better)>count(list[a])*15 {
                found.fixes[list[a]]=better;var list=list;list[a]=better;return list
            }
            // Nothing to mend when a real name is already there: "Christopher Columbus die", "old world wine".
            for s in max(0,a-2)...a {
                for e in s..<min(list.count,b+3) where e>a && (s==a || e>=b) && isName(list[s...e]) {return nil}
            }
            // Longest first, one word past either end, as in "Sporing Kansas City" and "The Kid Lario".
            for from in a>0 && ["the","a","like"].contains(list[a-1]) ? [a-1,a]:count(list[a])>20_000 ? [a]+(list.indices.first{$0>a && !plain(list[$0])}.map{[$0]} ?? []):[a] {
                for to in stride(from:min(list.count-1,b+1),to:from,by:-1) where to>a || from<a && to==a {
                    guard to-from<7 else{continue}
                    let run=Array(list[from...to]),said=run.joined(separator:" "),bytes=Array(said.utf8)
                    if isName(run[...]) {return nil}
                    func with(_ new:[String])->[String] {Array(list[..<from])+new+Array(list[(to+1)...])}
                    // "Bill Rowlings spouse" is Bill Rowling plus a possessive.
                    if said.hasSuffix("s"),to>a,isName(ArraySlice(run.dropLast()+[String(run.last!.dropLast())])) {return with(run.dropLast()+[String(run.last!.dropLast())])}
                    guard bytes.count>7 else{continue}
                    let limit=bytes.count>20 ? 2:1,digits=run.filter{$0.contains(where:\.isNumber)}
                    var best:(d:Int,id:Int64,name:String)?
                    func weigh(_ name:String,_ id:Int64) {
                        let d=Self.distance(bytes,Array(name.utf8),limit:limit)
                        // The 6th president is not a misspelled 8th.
                        if d>0,d<=limit,best.map({(d,id)<($0.d,$0.id)}) ?? true,name.split(separator:" ").map(String.init).filter({$0.contains(where:\.isNumber)})==digits {best=(d,id,name)}
                    }
                    rows("select name,page from name where name>?1||' ' and name<?1||'!' and length(name) between \(said.count-limit) and \(said.count+limit)",[run[0]]){weigh(Self.text($0,0),sqlite3_column_int64($0,1))}
                    // The slip may be in the first word, so look through pages with the rarest of the others.
                    if best==nil,let key=run.dropFirst().filter({count($0)>0 && !Self.filler.contains($0)}).min(by:{count($0)<count($1)}) {
                        rows("select title,id from page where id in (select rowid from find where find match ? order by rowid limit 1500)",["\""+key+"\""]){weigh(Self.words(Self.text($0,0)).joined(separator:" "),sqlite3_column_int64($0,1))}
                    }
                    guard let best else{continue}
                    let new=best.name.split(separator:" ").map(String.init)
                    // "Best selling game" is not a misspelled "best selling name": a well-known word is not a slip.
                    if new.count==run.count,zip(run,new).allSatisfy({$0==$1 || count($0)>=1500}) {continue}
                    for (k,w) in run.enumerated() where !new.contains(w) {found.fixes[w]=new.count==run.count ? new[k]:best.name}
                    return with(new)
                }
            }
            return nil
        }
        func corrected(_ list:[String])->[String] {
            var list=whole(list) ?? list,settled=Set<Int>(),alone=Set<Int>()
            // A real name is never a typo, however rare: "adobo" must not become "adobe".
            for n in stride(from:min(6,list.count),to:0,by:-1) {
                for i in 0...(list.count-n) where settled.isDisjoint(with:i..<i+n) && !list[i..<i+n].allSatisfy(Self.filler.contains) && isName(list[i..<i+n]) {if n>1 {settled.formUnion(i..<i+n)} else {alone.insert(i)}}
            }
            for i in list.indices where !settled.contains(i) && !Self.filler.contains(list[i]) {
                // "What does DNA stand for" is not about a DNA strand.
                if list[i].hasPrefix("stand"),i+1<list.count,list[i+1]=="for" {continue}
                // Pope Urban VIII is not Urban III, and once "Jsssica" is mended, "Jessica Hull" needs no more help.
                if Self.has(list[i],#"^[ivx]{2,}$"#) {continue}
                if !found.fixes.isEmpty,(max(0,i-4)...i).contains(where:{a in (i...min(list.count-1,i+4)).contains{b in b>a && isName(list[a...b])}}) {continue}
                let known=count(list[i])
                // "Brck" is a page too, but "Brck Lesnar" is not.
                if known>3 || alone.contains(i) {
                    // "County Meach": a real word, but only another spelling completes a name.
                    // "nitendo" is common enough to be in print, and still wrong.
                    if known<60,!alone.contains(i),let plain=repairs(list[i],inName:true).first,count(plain)>known*60,count(plain)>300 {found.fixes[list[i]]=plain;list[i]=plain;continue}
                    // A commoner word needs the whole name to fit: "Ricard Gere", "Battle of Briain".
                    var a=i,b=i
                    while a>0,!settled.contains(a-1),!Self.plainWords.contains(list[a-1]),!Self.asked.contains(list[a-1]),Self.similar[list[a-1]]==nil,!Self.filler.contains(list[a-1]) || (list[a-1]=="of" && a>1) {a-=1}
                    while b+1<list.count,!settled.contains(b+1),!Self.plainWords.contains(list[b+1]),!Self.asked.contains(list[b+1]),Self.similar[list[b+1]]==nil,!Self.filler.contains(list[b+1]) || (list[b+1]=="of" && b+2<list.count) {b+=1}
                    // "Population of Pureto Armuelles": the name starts after the "of".
                    if a<i,list[a]=="of" {a+=1}
                    guard list.count<12,b>a,b-a<6,let better=repairs(list[i],inName:true).first(where:{o in
                        var t=list;t[i]=o
                        if known<400,!alone.contains(i),(max(0,i-3)...i).contains(where:{a in (i...min(t.count-1,i+3)).contains{b in b>a && isName(t[a...b])}}) {return true}
                        return isName(t[a...b])
                    }) else{continue}
                    found.fixes[list[i]]=better;list[i]=better
                    continue
                }
                var options=repairs(list[i])
                // "zuckerburgs wife" is Zuckerberg plus a possessive.
                if list[i].hasSuffix("s"),list[i].count>5,count(list[i])==0 {
                    let stem=String(list[i].dropLast())
                    if count(stem)>3 || isName([stem]) {options=[stem]+options} else {options=repairs(stem)+options}
                }
                guard let first=options.first else{continue}
                // Prefer the spelling that completes a name with the words around it.
                let fits=options.first{o in
                    var t=list;t[i]=o
                    return (max(0,i-5)...i).contains{a in (i...min(t.count-1,i+5)).contains{b in b>a && isName(t[a...b])}}
                }
                found.fixes[list[i]]=fits ?? first
                list[i]=fits ?? first
            }
            return list
        }
        // "What year was that", "which one was shot" and "who plays the girl" name nobody of their own.
        let loose=before != nil && Self.has(Self.words(question).joined(separator:" "),#"^(?:and |so |ok )*(?:(?:for|in|of|from|on) )?(?:how many [a-z]+ (?:are|were|is|was) (?:there|in it|in them|total|out)\b.{0,12}|[a-z ]*\b(?:live|lives|living|speak|located|born|from|visit|eat|weather) (?:in )?there|when|where|why|how|(?:what|which) (?:year|date|day|month|film|movie|show|song|album|book|team|country|city|state|age|one|part|season)\b.{0,28}|which of (?:them|those)\b.*|(?:what|whats) (?:is |was )?the (?:capital|population|currency|language|flag|anthem|area|president|author|director|genre|plot|ending|main character|score|biggest city|largest city)|(?:who|whos|who is|who was|who plays|who played|who voices) (?:is |was )?the [a-z ]+)$"#)
        // Who or what the last reply named: HRT was hormone therapy, so "what does it do" is not about a racing team,
        // and "how old was he" after "who founded IKEA" is about the founder.
        let person=Self.has(question,#"\b(?:he|hes|his|him|she|shes|her)\b"#)
        // "How many people live there" after "Tokyo is the capital of Japan" is about Tokyo, the place the question did not name.
        let there=Self.has(question,#"\bthere\W*$"#),mentioned=Set(Self.words(before ?? ""))
        let kept=topic.map{t in said.map{Set(Self.words($0)).isSuperset(of:Self.words(t.replacingOccurrences(of:#" *\(.*\)"#,with:"",options:.regularExpression)))} ?? true} ?? false
        if !kept || person || there,Self.refersBack(question) || loose,let said {
            let opening=Array(Self.words(String(said.prefix(240)).replacingOccurrences(of:"['’]s\\b",with:"",options:.regularExpression)).prefix(28))
            let she=Self.has(question,#"\b(?:she|shes|her)\b"#)
            var from=0
            search:while from<opening.count {
                var step=1
                for n in stride(from:min(5,opening.count-from),to:there ? 0:1,by:-1) where !Self.filler.contains(opening[from]) && !Self.filler.contains(opening[from+n-1]) {
                    var hit:(Int64,String)?
                    rows("select id,title from name join page on id=page where name=? order by id limit 1",[opening[from..<from+n].joined(separator:" ")]){hit=(sqlite3_column_int64($0,0),Self.text($0,1))}
                    guard let hit else{continue}
                    step=n
                    if there {
                        guard !mentioned.isSuperset(of:opening[from..<from+n]),read(hit.0).contains(where:{$0.kind == .fact && $0.body.contains("population")}) else{break}
                    }
                    if person {
                        let parts=read(hit.0),page=" "+parts.map(\.body).joined(separator:" ").lowercased()
                        // "President of France" tells of births too, further down. A person's own page opens with one.
                        guard parts.contains(where:{$0.kind == .fact ? $0.body.contains("birth date") || $0.body.contains("birth place"):$0.kind == .lead && Self.has(String($0.body.prefix(260)),#"\bborn\b|\([^)]*\d{4} ?[–-]"#)}) else{break}
                        let women=page.components(separatedBy:" she ").count+page.components(separatedBy:" her ").count
                        let men=page.components(separatedBy:" he ").count+page.components(separatedBy:" his ").count
                        if women != men,(women>men) != she {break}
                    }
                    topic=hit.1
                    break search
                }
                from+=step
            }
        }
        // "Have you seen Titanic" was not looked up, but "who plays the girl" needs it.
        if topic==nil,loose,let before {let first=find(before,limit:300);topic=first.notes.first.map{String($0.source.dropFirst(Self.source.count))} ?? first.about}
        // "And the score" is not about a channel called And the Score.
        let question=before==nil ? question:question.replacingOccurrences(of:#"(?i)^\W*(?:(?:and|so|but|ok|okay|(?:what|how|wat|wut) (?:about|abt|bout|abut)|hbu)\b[\s,.]*)+"#,with:"",options:.regularExpression)
        // "The 29 president" is the 29th.
        let numbered=Self.words(question).joined(separator:" ").replacingOccurrences(of:#"\b(\d*(?:1[1-3]|[04-9]))(?= (?:us |american )?presi?d)"#,with:"$1th",options:.regularExpression).replacingOccurrences(of:#"\b(\d*1)(?= (?:us |american )?presi?d)"#,with:"$1st",options:.regularExpression).replacingOccurrences(of:#"\b(\d*2)(?= (?:us |american )?presi?d)"#,with:"$1nd",options:.regularExpression).replacingOccurrences(of:#"\b(\d*3)(?= (?:us |american )?presi?d)"#,with:"$1rd",options:.regularExpression)
        // Said with no country, "the vice president", "the senators" and "the 6th president" are the American ones.
        var spoken=numbered
        if topic==nil,before==nil,!Self.has(numbered,#"\b(?:us|usa|america|american|united states|state|roman|rome)\b"#),numbered.split(separator:" ").allSatisfy({count(String($0))>=1500 || Self.filler.contains(String($0)) || $0.count<3}) {
            for (p,w) in [(#"\b(\d+(?:st|nd|rd|th)|first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth) president$"#,"$1 president of the united states"),(#"\b(?:the )?vice president$"#,"the vice president of the united states"),(#"\bsupreme court\b(?! of)"#,"supreme court of the united states"),(#"\bsenators\b"#,"senators united states senate")] {spoken=spoken.replacingOccurrences(of:p,with:w,options:.regularExpression)}
        }
        let raw=corrected(spoken.split(separator:" ").map(String.init))
        let doubted=Self.doubts(question)
        var content=doubted ? []:raw.filter{!Self.filler.contains($0)}
        let pronoun=Self.has(question,#"\b(?:it|its|he|hes|she|shes|his|her|him|they|their|them|those|these)\b"#)
        var pages=[String:Double](),ids=[String:Int64]()
        var used=Set<Int>(),named=false
        let business=Self.has(question,#"\b(?:originally called|used to be called|ceo|found(?:ed|er|ers)|started|owns?|owner|headquarter(?:s|ed)|based|company|menu|stores?|locations|sells?|stock|makes)\b"#)
        let defines=Self.has(question,#"^\W*(?:what(?:['’]?s| is| are)|who(?:['’]?s| is| was)|define|explain|tell me about) (?!the\b)[\w' -]+\W*$"#)
        /// A name rather than an ordinary noun: its opening never writes it in small letters.
        func proper(_ title:String)->Bool {
            let plain=title.replacingOccurrences(of:#" *\(.*\)"#,with:"",options:.regularExpression)
            if plain.split(separator:" ").dropFirst().contains(where:{$0.first!.isUppercase || $0.first!.isNumber}) {return true}
            return read(ids[title]!).first.map{!$0.body.prefix(700).contains(plain.lowercased())} ?? true
        }
        // "Durban" is as common in print as many plain words, but in "population of Durban" it is the only name.
        let telling=content.filter{!Self.plainWords.contains($0) && !Self.asked.contains($0) && !Self.common.contains($0) && Self.similar[$0]==nil}
        for n in stride(from:doubted ? 0:min(6,raw.count),to:0,by:-1) {
            // "k bhavaneeswari" before "is k".
            func weak(_ w:String)->Int {Self.filler.contains(w) ? 2:Self.common.contains(w) || Self.plainWords.contains(w) ? 1:0}
            for i in (0...(raw.count-n)).sorted(by:{(weak(raw[$0]),$0)<(weak(raw[$1]),$1)}) where used.isDisjoint(with:i..<i+n) {
                let real=raw[i..<i+n].filter{!Self.filler.contains($0)},whole=i+n==raw.count && n>1 && i<=2
                if real.isEmpty && !whole && n<3 {continue}
                // "Die" is a page, but in "where did Raphael die" it is the question.
                if real.count==1 && !telling.isEmpty && !telling.contains(real[0]) {continue}
                // One everyday word is not a name, unless it is all that was asked.
                if real.count==1 && content.count>1 && telling != real && (count(real[0])>1500 || Self.common.contains(real[0])) {continue}
                // "Are dolphins fish" asks about dolphins, not the dolphin fish.
                if n>1,n+1==raw.count,i==1,["is","are","was","were"].contains(raw[0]),raw[i..<i+n].last!.count<9,!Self.has(question,#"\p{Lu}\w+ \p{Lu}"#),n==2 {continue}
                // "Tony Bennett (born 1969)" is a coach, but "where was Tony Bennett born" is about the singer.
                if n>2,["born","died"].contains(raw[i+n-1]),isName(raw[i..<(i+n-1)]) {continue}
                // "Population of North" is another name for a North Korea page, but the question went on to say Wales.
                if n>2,i+n<raw.count,Self.plainWords.contains(raw[i]),isName(raw[(i+n-1)...(i+n)]) {continue}
                let name=raw[i..<i+n].joined(separator:" ")
                var hits=[String]()
                func hit(_ s:OpaquePointer) {let t=Self.text(s,1);ids[t]=sqlite3_column_int64(s,0);hits.append(t)}
                rows("select id,title from name join page on id=page where name=? order by id limit 8",[name],hit)
                // "The pyramids" are in Egypt before they are a surf band called The Pyramids.
                if n>1,raw[i]=="the",!hits.isEmpty,links(ids[hits[0]]!)<500,!Self.has(question,#"^\W*who(?:s|'s|’s| is) the\b"#) {
                    var plain:(Int64,String)?
                    rows("select id,title from name join page on id=page where name=? order by id limit 1",[raw[i+1..<i+n].joined(separator:" ")]){plain=(sqlite3_column_int64($0,0),Self.text($0,1))}
                    if let plain,!hits.contains(plain.1),links(plain.0)>links(ids[hits[0]]!)*5 {ids[plain.1]=plain.0;hits=[plain.1]}
                }
                let exact = !hits.isEmpty
                // Wikipedia gives the plain title to the main meaning, so "gorilla" is the animal before the band.
                // "Mercury (planet)" is a main meaning too, ahead of "Mercury Records".
                func rank(_ t:String)->Int {Self.words(t).joined(separator:" ")==name ? 0:Self.words(t.replacingOccurrences(of:#" *\(.*\)"#,with:"",options:.regularExpression)).joined(separator:" ")==name ? 1:2}
                // H2O is water before it is a punk band, and "the civil war" is the American one: a title spelled the same loses to a far better known page.
                let known=hits.map{links(ids[$0]!)},most=known.max() ?? 0
                func obscure(_ t:String)->Bool {
                    let k=rank(t),kind=Self.words(t.range(of:#"\(.*\)"#,options:.regularExpression).map{String(t[$0])} ?? "")
                    return k<2 && links(ids[t]!)*(k==0 ? 10:3)<most && Set(kind).isDisjoint(with:raw)
                }
                let better=hits.enumerated().filter{rank($0.element)==2 && known[$0.offset]==most && hits.filter{rank($0)<2}.allSatisfy(obscure)}.map(\.element)
                hits=better+(0...2).flatMap{k in hits.filter{rank($0)==k && !better.contains($0)}}
                if hits.isEmpty,name.hasSuffix("s"),name.count>5,n>1 || real.count==content.count || topic==nil {rows("select id,title from name join page on id=page where name=? order by id limit 1",[String(name.dropLast())],hit)}
                if hits.isEmpty && n>1 && !real.isEmpty && !(pronoun && topic != nil) && !(n>2 && isName(raw[i+1..<i+n])) {rows("select id,title from (select page from name where name>?1||' ' and name<?1||'!' limit 400) join page on id=page order by id limit 2",[name],hit)}
                // "Japans prime minister" is the page Prime Minister of Japan.
                if hits.isEmpty,n>1,raw[i].hasSuffix("s") {rows("select id,title from name join page on id=page where name=? order by id limit 1",[raw[i+1..<i+n].joined(separator:" ")+" of "+raw[i].dropLast()],hit)}
                // "States" is also a song by Klinik, but "how many states" is not about them.
                if n==1,count(real.first ?? "")>1500 {hits.removeAll{links(ids[$0]!)<3000 && !Self.words($0).contains{$0.hasPrefix(name.prefix(4))}}}
                // Apple has a chief executive when it is the company, not the fruit.
                if business,let k=hits.firstIndex(where:{read(ids[$0]!).contains{$0.kind == .fact && Self.has($0.body,#"\b(?:industry|founders?|key people|area served):"#)}}) {hits.insert(hits.remove(at:k),at:0)}
                else if Self.has(question,#"\b(?:wrote|author|writer|novel|book)\b"#),let k=hits.firstIndex(where:{read(ids[$0]!).contains{$0.kind == .fact && Self.has($0.body,#"\b(?:author|playwright|writers?):"#)}}) {hits.insert(hits.remove(at:k),at:0)}
                else if Self.has(question,#"\b(?:seen|watched|watch|movie|film|starring|actor|actress|plays|played by|directed)\b"#),let k=hits.firstIndex(where:{read(ids[$0]!).contains{$0.kind == .fact && Self.has($0.body,#"\b(?:starring|director):"#)}}) {hits.insert(hits.remove(at:k),at:0)}
                // "Who sings Thriller" is about the song, not the kind of film.
                else if Self.has(question,#"\b(?:sings?|sang|singer of|song|album|rapped)\b"#) {
                    if let k=hits.firstIndex(where:{read(ids[$0]!).contains{$0.kind == .fact && Self.has($0.body,#"\bartist:"#)}}) {hits.insert(hits.remove(at:k),at:0)}
                }
                // "Chipotle" the company is under its full name, Chipotle Mexican Grill.
                else if business,n==1,!hits.isEmpty,topic==nil {
                    var firm:String?
                    rows("select id,title from (select page from name where name>?1||' ' and name<?1||'!' limit 200) join page on id=page order by id limit 4",[Self.words(hits[0]).joined(separator:" ")]){s in
                        let t=Self.text(s,1),id=sqlite3_column_int64(s,0)
                        if firm==nil,read(id).contains(where:{$0.kind == .fact && Self.has($0.body,#"\b(?:industry|founders?|key people|area served):"#)}) {ids[t]=id;firm=t}
                    }
                    if let firm {hits.insert(firm,at:0)}
                }
                // After a chat about a show, "the police chief" is someone in it and not the profession.
                if topic != nil && !defines {hits.removeAll{t in !proper(t)}}
                if exact,!hits.isEmpty,real.contains(where:telling.contains),real.count>1 || count(real[0])<4000 {named=true}
                hits=Array(hits.prefix(3))
                if hits.isEmpty {continue}
                for (k,h) in hits.enumerated() {pages[h]=max(pages[h] ?? 0,Double(n)*3+(k==0 ? 2:0)+(k==0 && (real.count==content.count || real==telling) && !(pronoun && topic != nil) ? 8:0))}
                if n>1 {used.formUnion(i..<i+n)}
            }
        }
        // In "how many grand slams did Federer win", Federer is the page to read, not Grand Slam.
        let line=raw.joined(separator:" ")
        let doer=line.range(of:#"\b(?:how many|how much|what|which|when|where|how|why)\b.*? (?:did|has|have|does|had) (.+?) (?:win|won|have|had|got|get|make|made|score|scored|play|played|lose|lost|write|written|sell|sold|direct|directed|star|starred|earn|earned|hold|held|been|invent|die|died|go|grow|live|own|weigh)\b"#,options:.regularExpression)
            .map{Self.words(String(line[$0]).replacingOccurrences(of:#"^.*? (?:did|has|have|does|had) "#,with:"",options:.regularExpression)).dropLast().filter{!Self.filler.contains($0)}} ?? []
        // A surname alone may not be a page title. Take the best-known pages that end in it.
        let key=doer.isEmpty ? telling:Array(doer)
        if !loose || named,key.count==1,!pages.keys.contains(where:{Self.words($0).contains(key[0])}) {
            var ending=[(Int64,String)]()
            rows("select id,title from page where id in (select rowid from find where find match ? order by rowid limit 150) order by id",["\""+key[0]+"\""]){s in
                let t=Self.text(s,1)
                if ending.count<2,Self.words(t.replacingOccurrences(of:#" *\(.*\)"#,with:"",options:.regularExpression)).last==key[0] {ending.append((sqlite3_column_int64(s,0),t))}
            }
            for (id,t) in ending {ids[t]=id;pages[t]=6}
        }
        if !doer.isEmpty {
            for t in pages.keys where !Set(doer).isDisjoint(with:Self.words(t)) {pages[t]!+=9}
        }
        // "How many radiants are there" after "The highest rank is Radiant" is still about the game, not a typeface.
        let echoed=topic != nil && Self.has(question,#"\bhow many\b.*\bthere\W*$"#) && telling.count==1 && ((said ?? "")+" "+lines(topic!).joined(separator:" ")).range(of:"(?i)\\b"+NSRegularExpression.escapedPattern(for:String(telling[0].prefix(max(4,telling[0].count-2)))),options:.regularExpression) != nil
        if loose && (!named || echoed) && topic != nil {pages.removeAll()}
        let about=topic != nil && pronoun && !pages.contains{$0.value>=8 && $0.key != topic}
        let strong = !about && (pages.values.contains{$0>=6} || (!pages.isEmpty && content.count<=2 && (topic==nil || content.contains{count($0)<300})))
        // "What year?" and "which one was shot" name nobody, so they are still about the last answer.
        let bare=loose && topic != nil && !strong
        if let before,back || bare {
            // "What about Messi" keeps the old question and changes who it is about.
            let earlier=corrected(Self.words(before)).filter{!Self.filler.contains($0)}
            if strong && topic != nil {
                let old=Set(Self.words(topic!))
                content+=earlier.filter{!old.contains($0) && !content.contains($0)}
            } else if topic==nil || bare || Self.doubts(question) || content.isEmpty {content+=earlier.filter{!content.contains($0)}}
        }
        // "How much does McGregor weigh" after a chat about Conor McGregor is still about him.
        // One word that is only his last name, as in "how tall is Jordan" after Michael Jordan, beats the country.
        let surname=topic.map{t in Self.words(t.replacingOccurrences(of:#" *\(.*\)"#,with:"",options:.regularExpression)).count>1 && telling==[Self.words(t.replacingOccurrences(of:#" *\(.*\)"#,with:"",options:.regularExpression)).last!] && !Self.has(question,#"^\W*where(?:s| is|'s|’s)\b"#) && lines(t).contains{$0.hasPrefix("birth date") || $0.hasPrefix("birth place")}} ?? false
        if surname {pages=[topic!:12]}
        // "What high school did Kobe go to" is about a person called Kobe, not the city.
        // "What is an abacus" opened Goldman Sachs, though there is a page called Abacus.
        if topic==nil,telling.count==1,let top=pages.max(by:{$0.value<$1.value})?.key,!Self.words(top).contains(telling[0]) {
            rows("select id,title from name join page on id=page where name=? and lower(title)=name limit 1",[telling[0]]){ids[Self.text($0,1)]=sqlite3_column_int64($0,0);pages=[Self.text($0,1):20]}
        }
        // Countries win World Cups as teams.
        if Self.has(question,#"\bworld cups?\b"#),!Self.has(question,#"\b(?:cricket|rugby|women)"#) {
            for t in pages.keys {rows("select id,title from name join page on id=page where name=? and title like '% national football team' or name=? limit 1",[Self.words(t).joined(separator:" ")+" national football team",Self.words(t).joined(separator:" ")+" national football team"]){ids[Self.text($0,1)]=sqlite3_column_int64($0,0);pages[Self.text($0,1)]=20}}
        }
        let called=telling.filter{$0 != "high"}
        if topic==nil,called.count==1,Self.titles(question) != nil || Self.has(question,#"\bschool did\b|\bcollege did\b|\bgo to (?:high )?(?:school|college)\b|\b(?:wife|husband|girlfriend|boyfriend|net worth)\b"#),pages.max(by:{$0.value<$1.value}).map({!lines($0.key).contains{$0.hasPrefix("birth ")}}) ?? true {
            var near=[(Int64,String)]()
            rows("select id,title from (select page from name where name>?1||' ' and name<?1||'!' limit 400) join page on id=page order by id limit 12",[called[0]]){near.append((sqlite3_column_int64($0,0),Self.text($0,1)))}
            if let who=near.first(where:{n in read(n.0).contains{$0.kind == .fact && $0.body.contains("birth date")}}) {ids[who.1]=who.0;pages=[who.1:14]}
        }
        if let topic,!strong,let last=Self.words(topic.replacingOccurrences(of:#" *\(.*\)"#,with:"",options:.regularExpression)).last,telling.contains(last) {pages[topic]=12}
        if let topic,back || bare,!strong || pronoun {
            if about {pages.removeAll()}
            pages[topic]=12
        }
        // "When was it founded" is only about the page before, or lines that name it.
        let subject=about ? Self.words(topic!.replacingOccurrences(of:#" *\(.*\)"#,with:"",options:.regularExpression)).last:nil
        // "20th president" and "Mike Ross" only count when the words sit together.
        var pairs=zip(content,content.dropFirst()).map{$0+" "+$1}
        for (i,w) in content.enumerated() where w.first!.isNumber && w.last!.isLetter {pairs+=content.dropFirst(i+2).map{w+" "+$0}}
        func together(_ s:String)->Double {
            guard !pairs.isEmpty else{return 0}
            let line=" "+Self.words(s).joined(separator:" ")
            return Double(pairs.filter{line.contains(" "+$0)}.count)
        }
        let ordinals=Set(content.filter{$0.first!.isNumber && $0.last!.isLetter})
        let office=Self.has(question,#"^\W*who(?:s|'s|’s| is) (?:the |now )"#)
        // A page says "the sixth president" where people type "6th".
        let spelled=["1st":"first","2nd":"second","3rd":"third","4th":"fourth","5th":"fifth","6th":"sixth","7th":"seventh","8th":"eighth","9th":"ninth","10th":"tenth"]
        var groups=content.map{[$0]+(Self.similar[$0] ?? [])+(spelled[$0].map{[$0]} ?? [])}
        let plainly=raw.joined(separator:" ")
        let told=content.count
        for (p,words) in Self.asks where Self.has(plainly,p) {content.append(words[0]);groups.append(words)}
        guard !groups.isEmpty || !pages.isEmpty else{return found}
        var heavy=content.map(weight)
        for i in heavy.indices.dropFirst(told) where content[i]=="incumbent" {heavy[i]=1}
        let total=max(1,heavy.reduce(0,+))
        let stems=groups.map{$0.map{Array($0.utf8.prefix(max(4,$0.utf8.count-2)))}}
        func matches(_ s:String)->[Bool] {
            // Compares bytes at each word start. Splitting into strings took most of the lookup time.
            var hit=[Bool](repeating:false,count:stems.count)
            var text=plain(s).lowercased()
            text.withUTF8{b in
                var inside=false
                for i in b.indices {
                    let c=b[i],word=(c>=97 && c<=122) || (c>=48 && c<=57) || c>=128
                    if word && !inside {
                        for (k,g) in stems.enumerated() where !hit[k] {
                            hit[k]=g.contains{stem in i+stem.count<=b.count && !stem.indices.contains{b[i+$0] != stem[$0]}}
                        }
                    }
                    inside=word
                }
            }
            return hit
        }
        func share(_ m:[Bool])->Double {zip(m,heavy).reduce(0){$0+($1.0 ? $1.1:0)}/total}
        for title in pages.keys where ids[title]==nil {
            rows("select id from name join page on id=page where name=? and title=? limit 1",[Self.words(title).joined(separator:" "),title]){ids[title]=sqlite3_column_int64($0,0)}
        }
        var wanted=Set(pages.keys.compactMap{ids[$0]})
        // Pages that contain all the telling words, most linked first. Drop the plainest word until something fits.
        var must=zip(groups,heavy).filter{$0.1>1.5}.sorted{$0.1>$1.1}.prefix(6).map(\.0)
        while !must.isEmpty,subject==nil {
            var hits=[Int64]()
            rows("select rowid from find where find match ? order by rowid limit 40",[must.map{"("+$0.map{"\""+$0+"\""}.joined(separator:" OR ")+")"}.joined(separator:" AND ")]){hits.append(sqlite3_column_int64($0,0))}
            wanted.formUnion(hits)
            if hits.count>4 || must.count<3 {break}
            must.removeLast()
        }
        let parts=wanted.sorted().flatMap(read)
        let ranked=parts.map{p->(Double,Part) in
            let hit=share(matches(p.title+" "+p.body))
            return (hit*10+log2(1+p.links)*0.7+(pages[p.title] ?? 0)*1.5+(p.lead ? 1:0),p)
        }.sorted{$0.0>$1.0}.prefix(40)
        var lines=[(score:Double,share:Double,title:String,text:String,fact:Bool)]()
        // "How tall" wants the line that gives the height as a number, even one that says "its height".
        let measure=content.firstIndex{["tall","high","long","heavy","weigh","deep","far","fast","big","large","wide"].contains($0)}.flatMap{Self.has(question,#"\bhow\b"#) ? $0:nil}
        // "What is Avogadro's number" wants the line with the value in it.
        let valued=Self.has(question,#"^\W*what(?:['’]?s| is| are)? .*\b(?:number|constant|value|formula|equation|speed|distance|temperature)\b"#)
        for (score,p) in ranked {
            let title=matches(p.title),named=pages[p.title] ?? 0
            for (i,s) in (p.kind == .fact ? p.body.components(separatedBy:" | "):Self.sentences(p.body)).enumerated() {
                if let subject,p.title != topic,!Self.words(s).contains(subject) {continue}
                var own=matches(s)
                let both=share(zip(own,title).map{$0 || $1})
                // "birth name: William Gates" says nothing new about Gates. Only what the title lacks counts.
                if p.kind == .fact {own=zip(own,title).map{$0 && !$1}}
                var points=both*14+share(own)*6+score*0.35+named+log2(1+p.links)*0.5
                if p.lead && i==0 {points+=3}
                // A fact box line is exact, so it beats a sentence that only mentions the word.
                if p.kind == .fact && share(own)>0 {points+=named>=5 ? 16:6}
                if both>0.4 {points+=min(2,together(s))*5}
                // The 18th president is not the 47th, so a line without the number is about someone else.
                if !ordinals.isEmpty {let said=Set(Self.words(s));points+=ordinals.allSatisfy{said.contains($0) || spelled[$0].map(said.contains)==true} ? 8:(-8)}
                if valued,named>=5,Self.has(s,#"=|10\^|\bvalue [^.]{0,30}\d|\bformula [^.]{0,20}[A-Z][a-z]?\d"#) {points+=p.lead ? 16:9}
                if let measure,own[measure] && named>=5 || share(own)>=0.4,Self.has(s,#"\d ?(?:km|m|cm|ft|mi|kg|lbs?|mph|kilomet\w*|met(?:er|re)s?|feet|miles|pounds)\b"#) {points+=18}
                if office && both>0.6 && Self.has(s,#"\b(?:current|incumbent|since (?:\w+ )?(?:\d+, )?20\d\d)\b"#) {points+=6}
                lines.append((points,named>=6 ? max(both,0.7):both,p.title,String(s.prefix(360)),p.kind == .fact))
            }
        }
        lines.sort{$0.score>$1.score}
        // A weak best match means the memory does not cover this. Say nothing rather than mislead.
        guard let best=lines.first(where:{l in
            if (pages[l.title] ?? 0)>=5 {return l.share>=0.6}
            return l.share>=0.75 && (pairs.isEmpty || together(l.title+" "+l.text)>0)
        }) else{return found}
        var size=0
        func add(_ title:String,_ text:String,fact:Bool=false) {
            if fact,let k=found.notes.firstIndex(where:{$0.source==Self.source+title && $0.text.hasPrefix("Details: ")}),size+text.count<=limit {
                let old=found.notes[k]
                found.notes[k]=Passage(source:old.source,text:old.text+" | "+text);size+=text.count
                return
            }
            let text=fact ? "Details: "+text:text
            guard found.notes.count<9,size+text.count<=limit,!found.notes.contains(where:{$0.text==text}) else{return}
            found.notes.append(Passage(source:Self.source+title,text:text));size+=text.count
        }
        // Start with who or what the page is about, so names, jobs and dates are always in view.
        if let first=parts.first(where:{$0.title==best.title && $0.lead}).flatMap({Self.sentences($0.body).first}) {add(best.title,String(first.prefix(360)))}
        for l in lines where l.share>=0.5 {add(l.title,l.text,fact:l.fact)}
        // The wanted detail may go by another name in the fact box, so fill the space with the rest of it.
        if (pages[best.title] ?? 0)>=5 {
            let have=found.notes.map(\.text).joined()
            for l in lines where l.fact && l.title==best.title && !have.contains(l.text) && size<limit*3/4 {add(l.title,l.text,fact:true)}
            for s in parts.first(where:{$0.title==best.title && $0.lead}).map({Self.sentences($0.body)}) ?? [] {add(best.title,String(s.prefix(360)))}
        }
        // An unknown word that none of the notes mention means they are about something else.
        if raw.contains(where:{w in w.count>4 && !Self.filler.contains(w) && w.allSatisfy(\.isLetter) && found.fixes[w]==nil && !found.fixes.values.contains(w) && count(w)==0 && !found.notes.contains{Self.words($0.source+" "+$0.text).contains(w)}}) {found.notes=[];return found}
        // "Tallest mountain in Africa" needs a line that says so. "The tallest mountain on Tanna" only misleads.
        // The Tempest and Hughes Airwest end in "est" without being the most of anything.
        let namesakes=Set(pages.filter{$0.value>=8}.keys.flatMap(Self.words).filter{$0.hasSuffix("est") && count($0)<1500})
        if topic==nil,let top=raw.first(where:{$0=="first" && content.prefix(told).allSatisfy{count($0)>=1500} && Self.has(raw.joined(separator:" "),#"^\W*(?:\w+\W+)?(?:who|whos|what|whats|which)\b"#) || $0.count>4 && $0.hasSuffix("est") && !["guest","request","forest","interest","contest","harvest","latest","west","midwest","protest","arrest","invest","suggest","priest","everest","bucharest","budapest"].contains($0) && !namesakes.contains($0)}) {
            let need=content.prefix(told).filter{$0 != top}.map{String($0.prefix(max(4,$0.count-2)))}
            // "The fifteenth-longest" is not the longest.
            func says(_ t:String)->Bool {
                let own=Self.words(t)
                guard let at=own.firstIndex(where:{$0==top || Self.similar[top]?.contains($0)==true}) else{return false}
                return at==0 || !Self.has(own[at-1],#"^(?:second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|one|\w+th|\d+\w*)$"#)
            }
            let fit=found.notes.indices.filter{k in
                let n=found.notes[k],line=Self.words(n.source+" "+n.text)
                return says(n.text) && need.allSatisfy{w in line.contains{$0.hasPrefix(w)}}
            }
            guard let k=fit.first else{found.notes=[];found.about=(pages[best.title] ?? 0)>=5 ? best.title:nil;return found}
            // The same words in the same order beat a line about the longest river of West Asia.
            let phrase=" "+raw.drop{$0 != top}.joined(separator:" ")
            let best=fit.first{(" "+Self.words(found.notes[$0].text).joined(separator:" ")).contains(phrase)} ?? k
            found.notes.insert(found.notes.remove(at:best),at:0)
        }
        // The exact facts go right after the opening line, where they are read first.
        if let k=found.notes.firstIndex(where:{$0.source==Self.source+best.title && $0.text.hasPrefix("Details: ")}),k>1 {found.notes.insert(found.notes.remove(at:k),at:1)}
        let cited=Set(found.notes.map{String($0.source.dropFirst(Self.source.count))})
        for p in parts where cited.contains(p.title) {found.evidence.formUnion(Self.evidence(p.title+" "+p.body))}
        return found
    }
}
