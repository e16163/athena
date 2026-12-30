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
    private static let similar=["named":["derives","name"],"decisions":["opinions","opinion"],"discovered":["identified","isolated","proposed"],"heavy":["weight","mass"],"fast":["speed"],"deep":["depth"],"far":["distance"],"biggest":["largest"],"tallest":["highest"],"highest":["tallest"],"movie":["film"],"oscar":["academy","award"],"oscars":["academy","award"],"ceo":["chief","executive","key"],"school":["education","university","college","attended","graduated","alma"],"collage":["education","university","college"],"college":["education","university","attended","graduated","alma"],"wife":["spouse","married","proposed","engaged"],"husband":["spouse","married","proposed","engaged"],"girlfriend":["dating","relationship","engaged"],"boyfriend":["dating","relationship","engaged"],"plays":["portrayed","starring","cast"],"originally":["founded","origin"],"based":["headquarters","hq","located","headquartered"],"headquartered":["headquarters","hq"],"born":["birth"],"died":["death"],"die":["death","died","killed","cause"],"old":["birth"],"designed":["architect","designer","design"],"directed":["director"],"wrote":["author","writer","written"],"founder":["founded","founders"],"started":["founded","founder"],"tall":["height","elevation"],"weigh":["weight"],"owns":["owner","parent"],"sings":["artist"],"sang":["artist"],"married":["spouse"],"kids":["children"],"parents":["mother","father"],"played":["portrayed","starring","cast"],"released":["release"],"population":["pop"],"us":["united","american"],"usa":["united"],"uk":["united","british"],"founded":["established"],"movies":["films"],"invented":["inventor"],"made":["created","developer","creator","manufacturer","produced"],"makes":["developer","manufacturer","produced"],"language":["languages"],"money":["currency"],"height":["elevation"],"starred":["starring","cast"],"stars":["starring","cast"],"cost":["budget","price"],"team":["club","clubs"],"position":["positions"],"cause":["causes","caused"],"symptoms":["symptom"],"ingredients":["ingredient","main"],"length":["runtime"],"long":["length","runtime"],"big":["area","size"],"won":["winner","win","champion","result","victory"],"win":["winner","won","champion","result","victory"],"fields":["field"],"field":["fields"],"high":["elevation","height"],"rings":["championships","titles"],"ring":["championship"],"trophies":["titles","championships"],"people":["population","populous"],"sell":["products"],"sells":["products"]]

    private let packed:Bool
    init(_ url:URL?) {
        // immutable=1: the bundle is read only, so SQLite must not try to create lock files beside it.
        guard let url,sqlite3_open_v2(url.absoluteString+"?immutable=1",&db,SQLITE_OPEN_READONLY|SQLITE_OPEN_URI|SQLITE_OPEN_FULLMUTEX,nil)==SQLITE_OK else{db=nil;packed=false;return}
        guard sqlite3_open_v2(url.absoluteString+"?immutable=1",&full,SQLITE_OPEN_READONLY|SQLITE_OPEN_URI|SQLITE_OPEN_FULLMUTEX,nil)==SQLITE_OK else{full=nil;packed=false;return}
        // The Mac file has a plain name list, the phone's is packed.
        var s:OpaquePointer?
        packed=sqlite3_prepare_v2(full,"select 1 from main.names limit 1",-1,&s,nil)==SQLITE_OK;sqlite3_finalize(s)
        if packed {for d in [db,full] {sqlite3_exec(d,"pragma temp_store=memory;create temp table names(name text,page integer,primary key(name,page)) without rowid",nil,nil,nil)};sqlite3_exec(full,"create temp view name as select * from temp.names",nil,nil,nil)}
        // Pages are numbered from best known to least known. The first look sees only the known ones.
        sqlite3_exec(db,"create temp view page as select * from main.page where id<=\(Self.famous);create temp view name as select * from \(packed ? "temp.names":"main.name") where page<=\(Self.famous)",nil,nil,nil)
    }

    private static let shorthand=["skool":"school","colege":"college","collge":"college","univeristy":"university","prezident":"president","wher":"where","teh":"the","eho":"who","woh":"who","hwo":"how","whta":"what","waht":"what","whrte":"where","whre":"where","hte":"the","adn":"and","taht":"that","wut":"what","wich":"which","becuz":"because","rn":"now","presdent":"president","presedent":"president","presidant":"president","ppl":"people","prez":"president","yr":"year","gov":"government","vs":"versus","abt":"about","thru":"through","cuz":"because"]
    nonisolated static func words(_ q:String)->[String] {spelled(q.contains("apitol ") ? q.replacingOccurrences(of:"(?i)\\bcapitol (?=of |city )",with:"capital ",options:.regularExpression):q).map{shorthand[$0] ?? $0}}
    nonisolated static func telling(_ q:String)->[String] {words(q).filter{!filler.contains($0)}}
    private nonisolated static func spelled(_ q:String)->[String] {
        tokens(q.lowercased().replacingOccurrences(of:"['’‘`]",with:"",options:.regularExpression)
            .replacingOccurrences(of:"æ",with:"ae").replacingOccurrences(of:"œ",with:"oe").replacingOccurrences(of:"ß",with:"ss").replacingOccurrences(of:"đ",with:"d").replacingOccurrences(of:"ø",with:"o").replacingOccurrences(of:"ł",with:"l").replacingOccurrences(of:"ı",with:"i")).map(plain)
    }
    nonisolated static func has(_ q:String,_ p:String)->Bool {q.range(of:"(?i)"+p,options:.regularExpression) != nil}
    /// "he", "what about…" and "ur wrong" only make sense with the message before.
    nonisolated static func refersBack(_ q:String)->Bool {
        has(q,#"^\W*(?:how|wat|wut|what) (?:abt|bout|abut)\b|\b(?:it|its|he|hes|she|shes|his|her|him|they|their|them|that|thats|this|those|these|there)\b|^\W*(?:and|what about|how about|hbu|or|also|so|why|when|where|no+|nope|nah|yes|yeah|really|sure|be specific|more|else|i mean|i meant)\b|\bwhat else\b"#) || doubts(q)
    }
    nonisolated static func doubts(_ q:String)->Bool {
        // "How much does he weigh? And are you sure?" asks something new first.
        if has(q,#"\b(?:who|what|whats|where|when|which|how)\b[^?]{6,}\?\W*\w"#) {return false}
        // "Ur wrong but ok, what is the capital of Australia" has moved on.
        if has(q,#"(?:[,.!]|\b(?:but|ok|okay|anyway|whatever|now))\W+(?:(?:ok|okay|so|now|anyway|fine|whatever|then|tell me)\W+)*(?:who|what|whats|where|when|which|how)\b(?:\W+\w+){2,}"#) {return false}
        return has(q,#"^\W*(?:(?:once )?again|still|that|thats|no|bro|bruh|ok)?\W*(?:once again |still )?(?:wrong|incorrect|false|not (?:right|true|correct))\W*$|^\W*(?:but |bro )?(?:you|u) should (?:really )?know(?: this| that| it)?\W*$|\b(?:you|u) (?:just |literally )?made (?:\w+ ){0,3}up\b|\b(?:you|u) (?:just |literally )?made up\b"#) || has(q,#"\b(?:ur|you'?re|you are|u r|u are|thats|that'?s|that is|its|it'?s) (?:so |just |all |confidently |completely )*(?:wrong|incorrect|false|not (?:right|true|correct))\b|\bwrong (?:ans|answer)\b|^\W*(?:nope|nah|wrong|false|incorrect)\W*$|\bmaking (?:\w+ ){0,2}up\b|\b(?:are |r )?(?:you|u) sure\b|\bconfidently wrong\b|\bhallucinat"#)
    }
    /// The user says the last answer is wrong, with or without their own version.
    nonisolated static func disputes(_ q:String)->Bool {
        if has(q,#"\bi (?:said|meant|mean|asked|want|wanted)\b|\bmy (?:name|dog|cat|friend|mom|dad|birthday)\b"#) || q.count>160 {return false}
        if doubts(q) {return true}
        if has(q,#"\b(?:who|what|whats|which|when|where|why|how)\b"#) {return false}
        return has(q,#"^\W*(?:no+|nah|nope|actually)\b.*\b(?:is|its|it's|was|were|are|hes|he|she|shes|did|didnt|does|won|has|had)\b|^\W*(?:yes|ya|yea|yeah)\b\W*(?:it|they|u|you|we|he|she|there|its|hes|that)\b.*\b(?:is|are|was|were|do|does|did|can|has|have|proven|true)\b|\bi thought (?:it|he|she|they)\b|\bmy (?:teacher|book|textbook) (?:said|says)\b"#)
    }
    /// Factual questions and bare names. Personal, creative, coding and language requests are the model's own work.
    /// "Is Harvard better than Georgia Tech for CS" has no page that settles it. It ran for half a minute, then picked one or gave up.
    nonisolated static func opines(_ q:String)->Bool {
        q.count<200 && has(q,#"\b(?:better|worse|best)\b"#) && has(q,#"\b(?:than|or|vs|versus)\b"#) && !has(q,#"^\W*(?:who|when|where|did|how)\b|\d|\b(?:better|best)[- ](?:known|selling|to)\b|\b(?:records?|average|score[ds]?|sold|sales|won|wins|season)\b"#)
    }
    nonisolated static func unschooled(_ q:String,_ s:String)->Bool {
        has(q,#"^\W*(?:where|what|which)\b.*\b(?:school|college|university|stud(?:y|ied)|educated|graduated?|degree)\b"#) && has(s,#"\b(?:never|didn['’]t|did not) (?:\w+ )?(?:finish(?:ed)?|complete[d]?|attend(?:ed)?|graduated?|go|went)\b|\bdropped out\b"#) && !has(s,#"\p{Lu}\p{Ll}+ (?:School|College|University|Academy|Institute)|University of"#)
    }
    nonisolated static func wants(_ q:String,followsUp:Bool)->Bool {
        if opines(q) {return false}
        let q=q.replacingOccurrences(of:#"(?i)^(\W*)wat\b"#,with:"$1what",options:.regularExpression).replacingOccurrences(of:#"(?i)\bwher\b"#,with:"where",options:.regularExpression).replacingOccurrences(of:#"\bwen(?= (?:did|was|is|were|does|do|will)\b)"#,with:"when",options:.regularExpression).replacingOccurrences(of:#"(?i)\bhu(?= (?:is|was|won|scored|made|plays|wrote)\b)"#,with:"who",options:.regularExpression)
            .replacingOccurrences(of:#"\b([A-Za-z])\.([A-Za-z])\.(?:([A-Za-z])\.)?"#,with:"$1$2$3",options:.regularExpression)
            // "From 1921-1922" is not a subtraction, "*Primo libro*" is not a product, and "[the band]" is not code.
            .replacingOccurrences(of:#"\b((?:1[0-9]|20)\d\d) ?[-–/] ?((?:1[0-9]|20)?\d\d)\b"#,with:"$1 to $2",options:.regularExpression)
            .replacingOccurrences(of:#"\*+([^*\n]{3,}?)\*+"#,with:"$1",options:.regularExpression)
        // A long question that asks who, when or where about a named thing is still a question of fact.
        if q.count<600,!q.contains("\n"),!q.contains("```"),!own(q),has(q,#"^\W*(?:in|on|at|as of|under|during|from|to)?\W*(?:who|when|where|which|how old is|what (?:is|was|were|are) the (?:\w+ ){0,4}(?:name|title|year|month|date|city|country)|what (?:exhibit|song|album|character|pseudonym|book|film|year|day|month|date|city|country|award|college|university|school))\b"#),
           q.ranges(of:#/[a-z,"] ?"?\p{Lu}\p{Ll}+/#).count>1 {return true}
        if specific(q) {return true}
        // "What patch for Dark Souls", "Whose quotation did Edison have" and "In Severance, whom does Mark replace" went straight to memory, which made up the answers.
        // Typed fast, without capitals: "airport code" is not programming, "wii u" is not "you", a "letter of credit" is not a letter to write, and a search has no question word.
        if q.count<200,!q.contains("\n"),!own(q),!has(q,#"[=+*^<>{}`\[\]]|\d\s*[-/x%]\s*\d|\b(?:i'm|im|me|my|mine|we|our|your|ur|should|write|rhymes?|if)\b|(?<!all )\bi\b(?! want for)"#) {
            if has(q,#"^\W*(?:what|whats|what's|what’s|which)\b.*\b(?:area|airport|telephone|phone|dialing|calling|country|zip|postal|post|dress|penal) code\b"#)
                || has(q,#"^\W*(?:who|when|where|what|which|how much)\b.*\b(?:wii u|can you (?:find|see|visit|buy|get)\b|letters? of (?:credit|marque|intent)|story (?:take|set|happen|based))"#)
                || has(q,#"^\W*(?:what|whats|what's|what’s)(?: is| was)? the \w+(?: \w+)? (?:called|named) in (?!spanish|french|german|english|italian|japanese|chinese|korean|latin|portuguese)\w+"#) {return true}
            let about=words(q)
            if (5..<20).contains(about.count),!has(q,#"\byou\b|\bu\b|[.!?;:] "#),has(q,#"^\W*(?:the )?(?:law|act|treaty|man|woman|person|country|city|king|queen|god|goddess|term|layer|process|knowledge|study|battle|book|movie|film|song|treatise|author|singer|actor|actress|inventor|founder)s? (?:that|who|which|of|for|where|in|from)\b|\b(?:actress|actor|singer|cast|author|album|release date|opening act|director|net worth|episode|idiom meaning|majors)\W*$"#),
               !has(q,#"^\W*(?:is|are|was|were|do|does|did|can|could|make|give|tell|explain|describe|list|name|help|show|create|plan|compare|how|why)\b"#) {return true}
        }
        // Initials are not the end of a sentence, and "Season 4, Episode 5" is not a sum.
        let ask=q.replacingOccurrences(of:#"\b(\p{Lu}|v|vs|Dr|Mr|Mrs|Ms|St|Jr)\."#,with:"$1",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)\b(?:season|episode|series|part|chapter|volume|version|s|e|ep)\.? ?\d+(?:\.\d+)*\b"#,with:"Part",options:.regularExpression)
        if q.count<600,!q.contains("\n"),!own(q),has(ask,#"^\W*(?:(?:in|on|at|across|according to|during|for|within|from|as of) [^?]{2,140}?, )?(?:on |in |at |to |from |for )?(?:who|whom|whose|when|where|which|what|how (?:many|old|much|long|was|were|did))\b[^?]*\?\W*$"#),
           !has(ask,#"[.!;:] |[=+*^<>{}`$\\]|\b(?:i|you|my|me|we|your|if|should|would|could|code|function|error|keyword|command|mean|means|python|java|javascript|sql|html|css|swift|calculate|solve|translate)\b"#),
           ask.split(separator:" ").dropFirst().filter({$0.drop{!$0.isLetter}.first?.isUppercase==true && $0.count>1}).count>1,ask.ranges(of:#/\b\d+(?:\.\d+)?\b/#).filter({ask[$0].count != 4}).count<2 {return true}
        // "Who sings call me maybe" is about a song, whatever its words are.
        if q.count<200,!q.contains("\n"),has(q,#"^\W*who (?:sang|sings|sung|wrote|recorded|performed|played|plays|directed|won|does the song)\b"#),!has(q,#"\bwho won (?:it|that|this|then|us|me)\W*$|[=+*^<>{}]"#) {return true}
        let body=q.replacingOccurrences(of:#"(?i)^\W*(?:(?:hey|hi|yo|ok|okay|so|and|please|athena|bro|hm+|quick question|(?:can|could) (?:you|u) tell me|do (?:you|u|y)\s?k(?:now)?|tell me|i wonder|remind me)[\s,.:]+)+"#,with:"",options:.regularExpression)
        // The stored pages have no formulas in them, so "what is the quadratic formula" is the model's own work too.
        if has(q,#"^\W*(?:what|whats|what's|what’s)(?: is)? the \w+ (?:formula|equation)\W*$"#) {return false}
        // Recipes and cooking are the model's own work.
        if has(q,#"\b(?:to|i|you|u|we|be|for) (?:\w+ )?(?:cook|bake|grill|roast|boil|fry|reheat)\b|^\W*(?:cook|bake|grill|roast|boil|fry|reheat)\b|\b(?:recipe|pancakes?|medium rare)\b|\bbe cooked\b"#),q.count<200 {return false}
        if has(q,#"^\W*(?:how|hwo) (?:to|do i|do you|can i) (?:make|take|fix|clean|get|set|turn|change|install|remove|tie|use)\b"#) {return false}
        guard q.count<200,!q.contains("\n"),!has(q,#"^\W*(?:please |can you |could you |help me )*write\b"#),!has(q,#"\b(?:draw|(?<!the )plot|graph|poem|story|email|essay|translate|synonym|antonym|rhyme|spell|quiz|teach me|should i|recommend|suggest|calculate|solve)\b|\b(?:alphabetical|in order|reverse order|numerals?|dashes|letters?|sentences?|paragraph|bullets?|rewrite|summari[sz]e|spelled|uppercase|lowercase|capital letters|shorter|longer|rephrase)\b|\bin (?:spanish|french|german|italian|japanese|chinese|korean|vietnamese|latin|portuguese)\b|[=+*^<>{}\[\]]|\w\([^)]*\)|\d\s*[-/x%]\s*\d"#) else{return false}
        // "When did JavaScript come out" is history. "How do I sort in JavaScript" is not.
        if has(q,#"\b(?:code|function|python|javascript|java|sql|html|css|regex|error|exception)\b|c\+\+"#),!has(body,#"^\W*(?:who|when|what year)\b"#),!has(body,#"^\W*what(?:s|'s| is) (?:the )?(?:[\w-]+ )?(?:function|code|python|javascript|java|sql|html|css)\W*$"#),!has(q,#"\b(?:named|name come from|get its name|created|invented|owned|founded|older|came out|come out|released)\b"#) {return false}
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
            // Typed like a search: "the cast of beauty and the beast tv series", "season 6 of house of cards release date".
            || !followsUp && words(body).count<=18 && has(body,#"^\W*(?:the|current|season \d+|for the|\w{4,}s (?:that|who|which)) \w+|\b(?:release date|cast|album|episode|season \d+|s\d+ ?ep? ?\d+|percentage|population)\b"#) && !has(body,#"[.!] \w"#) && words(body).count>=4 && (!has(body,#"\b(?:is|was|were|are|stop)\b"#) || has(body,#"\bcalled(?: the| an?)?\W*$"#))
    }

    /// The question without its brackets, quotations and the stops in "Inc. v." and "U.S.", which are not ends of sentences.
    nonisolated static func bared(_ q:String)->String {
        q.replacingOccurrences(of:#"\([^)]*\)|[“"][^”"]*[”"]"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"\bi\.i\.d\."#,with:"iid",options:.regularExpression)
            .replacingOccurrences(of:#"\b(?:\p{Lu}|v|vs|Inc|Co|Corp|Ltd|Dr|Mr|Mrs|Ms|St|Jr|al|No|e\.g|i\.e|approx)\."#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)\bif and only if\b"#,with:"exactly when",options:.regularExpression)
    }
    /// "Yes, what role did it play" and "hmm u should tbh, what about Canada" open with a reaction. It hid the question from the lookup.
    nonisolated static func unprefaced(_ q:String)->String {
        q.replacingOccurrences(of:#"(?i)^\W*(?:yes|yeah|yea|yep|yup|no|nah|ok(?:ay)?|k|h+m+|lol|lmao|haha|good|nice|cool|great|thanks|thank you|thx|damn|wow|right|true|sure|alright|fair|interesting)\b(?:[ ’'\w]{0,32})[,.!;]+\s*(?:(?:uh+|um+|so|and|but|ok) )*(?=(?:what|whats|who|whos|whom|whose|where|when|why|how|which|is|are|was|were|did|does|do|can|could|has|have|tell me)\b)"#,with:"",options:.regularExpression)
    }
    /// "The former won him Academy Awards" does not say which film. Such a line brings the one before it.
    nonisolated static func rooted(_ text:String,_ lines:[String])->String {
        guard has(text,#"^(?:the (?:former|latter|film|movie|album|song|book|novel|series|show|game|two|pair)|it|this|these|both|they)\b"#),let i=lines.firstIndex(of:text),i>0,lines[i-1].count<400,!has(lines[i-1],#"^[a-z][a-z ]{2,30}: "#) else{return text}
        return lines[i-1]+" "+text
    }
    /// "Who is Ryan Day" made one man of a snooker player and a football coach. The best known page with exactly that name answers alone.
    func whois(_ q:String)->(notes:[Passage],also:String?)? {
        guard let r=q.range(of:#"(?i)^\W*(?:(?:yo|hey|ok(?:ay)?|so|and|h+m+)\b\W*)*who(?:['’]?s| is| was) (?=[\p{L}'’.-]+ [\p{L}'’.-]+(?: [\p{L}'’.-]+)?\W*$)"#,options:.regularExpression) else{return nil}
        let name=Self.words(String(q[r.upperBound...]))
        guard name.count>1,!Self.has(q,#"\b(?:the|a|an|his|her|their|my|your|he|she|it|they|that|this|better|older|taller|and|or|in|of|on|at|now)\b"#) else{return nil}
        var pages=[(id:Int64,title:String,links:Int64)]()
        rows("select id,title,links from name join page on id=page where name=? order by links desc limit 12",[name.joined(separator:" ")]){pages.append((sqlite3_column_int64($0,0),Self.text($0,1),sqlite3_column_int64($0,2)))}
        // "John Smith" is also a name the Doctor goes by. A page titled with the name comes before one that only answers to it.
        let titled=pages.filter{Self.words($0.title.replacingOccurrences(of:#" \([^)]*\)$"#,with:"",options:.regularExpression))==name}
        guard let page=titled.first ?? pages.first else{return nil}
        let also=titled.dropFirst().first{$0.id != page.id && $0.links*4>page.links && $0.title.hasSuffix(")")}?.title
        let all=read(page.id),opening=all.filter{$0.kind != .fact}.flatMap{Self.sentences($0.body)}.prefix(5)
        guard let first=opening.first,Self.has(first,#"\b(?:born|is an?|was an?|is the|was the)\b"#) else{return nil}
        return (opening.map{Passage(source:Self.source+page.title,text:$0)},also)
    }
    nonisolated static func rankedWork(_ q:String)->Bool {
        has(q,#"\b(?:first|last|best|biggest|highest|most|top)\b"#) && has(q,#"\b(?:albums?|songs?|singles?|movies?|films?|books?|novels?|shows?|grammys?|oscars?|emmys?|awards?)\b"#)
    }
    /// Bijan Robinson's draft pick came with those of four other Robinsons, and Apple's Tim Cook was "also a historian". A full name keeps out others who share the last name.
    nonisolated static func onePerson(_ q:String,_ notes:[Passage])->[Passage] {
        func bare(_ s:String)->[String] {words(String(s.dropFirst(source.count)).replacingOccurrences(of:#" \([^)]*\)$"#,with:"",options:.regularExpression))}
        guard let top=notes.first?.source,!has(q,#"\b(?:brothers?|sisters?|siblings?|father|dad|mother|mom|sons?|daughters?|wife|husband|parents?|family|related|relatives?|kids?|children|married|cousins?|uncle|aunt|or|vs|and)\b"#) else{return notes}
        let name=bare(top),asked=Set(words(q.replacingOccurrences(of:#"['’]s\b"#,with:"",options:.regularExpression)))
        guard name.count>1,name.count<4,name.allSatisfy({$0.allSatisfy(\.isLetter)}),Set(name).isSubset(of:asked) else{return notes}
        return notes.filter{n in
            let other=bare(n.source)
            return n.source==top || other.last != name.last || other.count>4 || other != name && Set(other).isSubset(of:asked)
        }
    }
    /// The captain on the 2026 World Cup page was given as the captain in 2018. When the page for the year asked about is there, its other years go.
    nonisolated static func rightYear(_ q:String,_ notes:[Passage])->[Passage] {
        let year=#"\b(?:1[0-9]|20)\d\d\b"#
        guard let r=q.range(of:year,options:.regularExpression),q[r.upperBound...].range(of:year,options:.regularExpression)==nil,!has(q,#"\b(?:before|after|since|next|previous|last|first|until|compared?|other)\b"#) else{return notes}
        let asked=String(q[r]),pages=Set(notes.map(\.source))
        return notes.filter{n in
            guard let y=n.source.range(of:year,options:.regularExpression),n.source[y] != asked else{return true}
            return !pages.contains(n.source.replacingCharacters(in:y,with:asked))
        }
    }
    /// Asked for the captain in 2018, it named the captain of 1998. True when every line naming the person or place in the answer is about another year.
    nonisolated static func otherYear(_ q:String,_ answer:String,_ notes:[Passage])->Bool {
        func years(_ s:String)->[Int] {
            s.matches(of:#/\b(?:1[0-9]|20)\d\d\b/#).compactMap{Int(s[$0.range])}
        }
        let asked=Set(years(q));guard asked.count==1,let y=asked.first,has(q,#"\bwho\b"#),!has(q,#"\b(?:before|after|since|until|born)\b"#) else{return false}
        let known=Set(words(q))
        let named=answer.matches(of:#/\b\p{Lu}[\p{L}’'-]{2,}/#).filter{$0.range.lowerBound != answer.startIndex || answer[$0.range].count>4}.map{String(answer[$0.range])}.filter{!known.contains($0.lowercased()) && !["The","World","Cup"].contains($0)}
        guard let name=named.last(where:{n in notes.contains{$0.text.contains(n)}}) else{return false}
        let lines=notes.filter{$0.text.contains(name)}
        return lines.allSatisfy{n in
            let all=years(n.source+" "+n.text)
            guard let low=all.min(),let high=all.max() else{return false}
            return !(low...high).contains(y) && !has(n.text,#"\b(?:since|from|became|becomes|began|appointed|elected|took|born|until)\b"#)
        }
    }
    /// "Hmmm, Bruno Mars?" asks nothing. It is a name, and the page's opening is the answer.
    nonisolated static func onlyNames(_ q:String,_ title:String)->Bool {
        let bare=q.replacingOccurrences(of:#"(?i)^\W*(?:(?:h+m+|uh+|um+|ok(?:ay)?|so|well|and|but|yo|hey|i mean|what about|how about|(?:do )?(?:you|u) know)\b\W*)+"#,with:"",options:.regularExpression)
        let name=words(title.replacingOccurrences(of:#" \([^)]*\)$"#,with:"",options:.regularExpression))
        // "What's my name?" is about the person asking, not Rihanna's song.
        return !name.isEmpty && words(bare)==name && !has(bare,#"\b(?:i|i['’]m|im|me|my|mine|you|your|yours|we|us|our)\b"#)
    }
    /// "Where did Ludwig Fischer die" got Vienna, where his page says he sang. True when no line has both the place and the birth or death.
    nonisolated static func misplaced(_ q:String,_ answer:String,_ lines:[String])->Bool {
        guard has(q,#"\bwhere\b"#) else{return false}
        let about:String
        if has(q,#"\b(?:die|died|dies|dead|death|pass(?:ed)? away|killed|murdered|assassinated)\b"#) {about=#"\b(?:die[ds]?|death|dead|killed|murdered|assassinated|passed away|buried|shot|executed|suicide|crash\w*)\b"#}
        else if has(q,#"\b(?:born|birthplace)\b"#) {about=#"\b(?:born|birth|birthplace|native of|raised)\b"#} else{return false}
        let place=Set(answer.matches(of:#/\b\p{Lu}[\p{L}’'-]+/#).flatMap{evidence(String(answer[$0.range]))}).subtracting(evidence(q)).subtracting(months).subtracting(["he","she","they","his","her","the","in","at","on","it"])
        return !place.isEmpty && !lines.contains{has($0,about) && !place.isDisjoint(with:evidence($0))}
    }
    /// "Who is Bijan Robinson" was answered in 2 seconds and doubted for 7 more. Every word of the answer has to be in the opening of that very page.
    nonisolated static func introduces(_ q:String,_ s:String,_ title:String,_ lines:[String])->Bool {
        let bare=q.replacingOccurrences(of:#"(?i)^\W*(?:(?:yo|hey|ok(?:ay)?|so|and|h+m+)\b\W*)*(?:who|what)(?:['’]?s| is| was| are| were)\s+(?:an? |the )?"#,with:"",options:.regularExpression)
        guard bare != q,onlyNames(bare,title) else{return false}
        return unsupported("x "+s,Set(evidence(([q,title]+lines.prefix(2)).joined(separator:" ")))).isEmpty
    }
    /// One exact fact, asked in one sentence, that is not looked up: code, science, law. Nothing else checks these, so they are asked again.
    /// "In JavaScript what is '5' + 5" is worked out, not recalled, and "55" never sounded sure enough.
    nonisolated static func codes(_ q:String)->Bool {
        has(q,#"\b(?:python|javascript|js|java|typescript|ruby|php|swift)\b"#) && !has(q,#"\b(?:who|when|year|version|created|invented|released)\b"#)
            && has(q,#"\b(?:in|using) (?:python|javascript|js|java|typescript|ruby|php|swift)\b|\b(?:method|function|keyword|error|operator|string|list|array|loop|class|variable|raise|return|print)s?\b|\w\(|\]\["#)
    }
    nonisolated static func recollects(_ q:String)->Bool {
        let bare=bared(q)
        guard q.count<900,!q.contains("\n"),words(q).count>=6,!own(q),!explains(q),has(bare,#"\?\W*$"#),
              has(bare,#"\b(?:who|whom|whose|when|where|which|what|how (?:many|much|old|long|large|tall|far))\b"#),
              !has(bare,#"\b(?:i|i'm|im|me|my|mine|you|your|we|our|if|suppose|assume|given|let|each|every|calculate|compute|solve|find|write|translate|rhymes?|should|output|print|probability|left|total|remainder|sum|product|next number|sequence|percent of)\b"#),
              bare.ranges(of:#/[.!?;:][”"’']? +\S/#).isEmpty else{return false}
        let amounts=bare.replacingOccurrences(of:#"\b(?:1[0-9]|20)\d\d\b|\d+(?:st|nd|rd|th)\b"#,with:"",options:.regularExpression)
        return amounts.ranges(of:#/(?:^|[\s$€£])\d+(?:[.,]\d+)*/#).count<2
    }
    /// A long, exact question about the world: "what was China's steel export volume in 2019, in million tonnes?" These skipped the lookup and every check, and 22 of 26 answers were made up from memory.
    /// Sums, puzzles, code and anything about the user give their own facts, so they stay the model's own work.
    nonisolated static func specific(_ q:String)->Bool {
        let bare=bared(q)
        // "From AD 412 to AD 426, how many years" gives both ends, so it is a sum.
        if has(bare,#"\bhow many (?:years|months|days|decades|centuries)\b"#),bare.ranges(of:#/\b\d{3,4}\b/#).count>1 {return false}
        guard q.count<900,!q.contains("\n"),words(q).count>=12,!own(q),has(bare,#"\?\W*$"#),
              has(bare,#"\b(?:who|whom|whose|when|where|which|what|how (?:many|much|old|long|large|tall|far))\b"#),
              !has(bare,#"[=+*^<>{}`$\\]|\b(?:i|i'm|im|me|my|mine|you|your|we|our|if|suppose|assume|given|let|each|calculate|compute|solve|find|write|code|function|translate|rhymes?|should|would|output|print|probability|equation)\b"#),
              // "A truck leaves at 45 mph. When does the car catch it?" gives its facts first.
              bare.ranges(of:#/[.!?;][”"’']? +\S/#).isEmpty else{return false}
        // Something named, not just the first word: a place, person, act, study or acronym.
        return bare.split(separator:" ").dropFirst().contains{let w=$0.drop{!$0.isLetter};return w.first?.isUppercase==true && w.count>1}
    }

    /// Asked who it is, it looked itself up and said it was made by another company. What it is, is in its instructions.
    nonisolated static func itself(_ q:String)->Bool {
        has(q,#"^\W*(?:(?:hey|hi|yo|ok|so|and|wait|but|athena)\W+)*(?:(?:who|what|wat|how old|where|which (?:ai|model)) (?:exactly )?(?:are|r) (?:you|u|ya)\b(?!r)|(?:who|what company|which company) (?:made|created|built|trained|developed|designed|owns|runs|programmed|invented) (?:you|u)\b|(?:what|whats|what['’]s) (?:is |are )?(?:your|ur) (?:name|model|purpose|creator|developer|version|real name)\b|(?:what|which) (?:ai|model|llm|language model|company)(?: \w+)? (?:are|r|made|built) (?:you|u)\b|(?:are|r) (?:you|u) (?:an? |the |really |actually |just |based on |made by |running on |powered by )*(?:ai|bot|robot|human|person|real|alive|conscious|sentient|chat ?gpt|gpt\S*|claude|gemini|llama|qwen\S*|grok|siri|alexa|openai|google|anthropic|alibaba|apple|language model|llm|online|offline|connected)\b)"#)
    }
    /// Sums, puzzles, word questions and small talk are thinking, not facts. Notes only distract from them.
    /// No page matched "who sang in the arms of an angel", and the Beatles were made up. A name needs a witness then.
    nonisolated static func asksName(_ q:String)->Bool {has(q,#"^\W*(?:(?:so|but|and|ok|yo|hey)\W+)*(?:who|whos|who['’]s|when|what (?:song|band|movie|film|show|book|year))\b"#) && !own(q) && !explains(q)}
    nonisolated static func own(_ q:String)->Bool {
        if has(q,#"^\W*(?:what['’]?s|what is|do (?:you|u) (?:know|remember)) my name\b|^\W*who am i\W*$"#) {return true}
        // "Nice" after an answer got the city in France, and "ok cool" got the history of coolness.
        if has(q,#"^\W*(?:(?:ok(?:ay)?|oh|ah|yeah|yep|yes|no|hm+|lol|wow|that['’]?s|thats|very|so|pretty|all|got|it|bro|man|dude|cool|nice|great|thanks)\b\W*)*(?:nice|cool|great|good|awesome|sweet|perfect|amazing|thanks|thank (?:you|u)|thx|ty|ok(?:ay)?|k|bet|word|true|right|fair|interesting|sure|damn|dope|fire|got it|makes sense|alright)(?: (?:bro|man|dude|then|enough|so much|a lot))?\W*$"#) {return true}
        // "Hmm surprised you got that one" is praise, not a question.
        if has(q,#"^\W*(?:hm+\W*|ok\W+|lol\W+)?(?:surprised|impressive|not bad|well done|bruh|damn|(?:nice|good|great) (?:bro|one|job|work|man|dude|try|stuff))\b"#),!has(q,#"\?|\b(?:who|what|whats|when|where|which|why|how)\b"#) {return true}
        if has(q,#"\bhow many (?:milli|centi|kilo|deci)?(?:grams?|gram|met(?:er|re)s?|lit(?:er|re)s?|kg|cm|mm|km|ml|inches|feet|yards|miles|ounces|pounds|cups|seconds|minutes|hours) (?:is|are|in|equals?|make)\b"#) {return true}
        return has(q,#"\b(?:what|whats|what['’]s) (?:is )?(?:the )?(?:time|date|day)(?: is it| it is)?(?: right)?(?: now| today)?\W*$|\bwhat (?:time|day|date|year) is it\b|^\W*(?:push|move|make|change|rename|cancel|add|remove|shorten|put|use|call|switch) (?:it|that|this|them)\b|\bif (?:today|tomorrow|yesterday|the day)\b|\bwhat day (?:comes|is it in|will it)\b|\b(?:hexadecimal|binary|octal|decimal|convert)\b(?! (?:search|star|tree|places?))|\bhow many (?:letter )?\w['’]?s (?:are |r )?(?:there )?in\b|\b(?:plural|past tense|present tense|opposite|synonyms?|antonyms?) (?:of|for)\b|\b(?:another|\w+) word for\b|\bwhich is (?:right|correct)\b:?|\bpart of speech\b"#)
        || has(q,#"\b(?:probability|chance) of (?:rolling|getting|drawing|flipping)\b|\bprobability the\b|\bhow many (?:ways|orders)\b|\bin how many (?:ways|orders)\b|\b(?:smallest|least|fewest|minimum) number of\b.*\b(?:needed|certain|guarantee\w*|sure)\b|\bhow many \w+ (?:must|do|would|are|should)\b.*\bto (?:be (?:certain|sure)|guarantee)\b|[¿¡]|\bsquare root\b|\b(?:squared|cubed)\b|\bto the \w+ power\b|\bnext prime\b|\bperimeter of an? (?:square|rectangle|triangle)\b|\bdegrees (?:celsius|fahrenheit) (?:in|to)\b|\bkm/h\b|\bweighs? more\b|\bheavier, an?\b"#)
        || has(q,#"\b(?:one word|yes or no)(?: only)?\W*$|\bexactly (?:\w+) (?:words?|uses|things|items)\b|\bone word only\b|\bmean in (?:english|spanish|french|german)\b|\blist (?:them|all \w+) from\b|\bexactly how old\b|\breturn only\b|\btime complexity\b|\bgit (?:command|branch|commit)\b"#)
        || has(q,#"^\W*(?:hey|sup|yo|hello|hi|bye|goodbye|good ?(?:night|morning|evening)|never ?mind|lol|ugh|haha|wow|make me laugh|what'?s up|wanna|wassup|hru|gn|gm)\b(?! (?:who|what|whats|whos|when|where|which|how|is|are|did|does)\b)(?:\W+\w+){0,3}\W*$|\btell me (?:a joke|something)\b|\bsad for no reason\b|\byou'?re (?:really |so |very )?(?:helpful|cool|nice|funny)\b"#)
    }

    /// The question names a little-known page outright, like "2003 Badminton Asia Championships". A better-known page near it gave the wrong city.
    func names(_ q:String)->Bool {
        guard full != nil else{return false}
        let w=Self.words(q),told=Set(Self.telling(q))
        // "first woman" and "2020 presidential election" are obscure page names too. A name is typed with a capital.
        let big=Set(q.split(separator:" ").dropFirst().filter{$0.first{$0.isLetter}?.isUppercase==true}.flatMap{Self.words(String($0))})
        guard w.count>3,!big.isEmpty else{return false}
        for n in stride(from:min(7,w.count-2),to:1,by:-1) {for i in 0...(w.count-n) where told.contains(w[i]) && told.contains(w[i+n-1]) && !big.isDisjoint(with:w[i..<i+n]) {
            var known=false,some=false
            wide=true;rows("select page from name where name=? order by page limit 1",[w[i..<i+n].joined(separator:" ")]){some=true;known=sqlite3_column_int64($0,0)<=Self.famous};wide=false
            if some {return !known}
        }}
        return false
    }
    /// One name, date, place or number answers it. "What did Isaac Newton discover" needs more than one.
    nonisolated static func single(_ q:String)->Bool {
        has(q,#"^\W*(?:(?:in|on|at|from|to|for|by|of|off|under|during|after|with) )*(?:who|whos|who's|whom|whose|when|where|which|how (?:many|much|old|tall|long|far|high|big|fast|deep|heavy|large)|(?:what|whats|what's) (?:(?:is|was|were|are) (?:the )?(?:first |last |full |real |original |current |exact )*(?:name|capital|date|year|number|population|title|height|length|color|colour)\b|year|day|date|month|city|country|state|time|team|name|percentage|age))\b"#)
    }
    /// Asked for the day, "in 1942" is only part of an answer.
    nonisolated static func undated(_ q:String,_ text:String)->Bool {
        has(q,#"\b(?:what|which|exact) (?:exact )?(?:day|date)\b|\bday,? (?:and )?month\b|\bmonth,? (?:and )?day\b|\brelease date\b"#) && has(text,#"\b(?:1\d|20)\d\d\b"#) && !has(text,#"\b\d{1,2}(?:st|nd|rd|th)?\b"#)
    }
    static let famous=1_300_000
    private var full:OpaquePointer?,wide=false
    /// All 4.5 million pages, for a question the known ones could not answer. Seen at once, "Who Killed Tupac" (a TV series) hid who did.
    func farther(_ q:String)->[Passage] {
        guard full != nil else{return []}
        wide=true;defer {wide=false}
        return more(q,[],most:10)
    }
    /// The name list is packed 512 names at a time. The few packs a search needs are opened into a table of their own.
    private var unpacked=Set<String>()
    private func open(_ values:[String],_ range:Bool) {
        guard packed,let from=values.first else{return}
        // A search for "john …" runs from "john " to "john!".
        let to=range ? from.trimmingCharacters(in:.whitespaces)+"!":from
        if unpacked.count>600 {sqlite3_exec(db,"delete from temp.names",nil,nil,nil);sqlite3_exec(full,"delete from temp.names",nil,nil,nil);unpacked=[]}
        var packs=[(String,Int,Data)](),s:OpaquePointer?
        guard sqlite3_prepare_v2(full,"select first,size,data from main.names where first<=?2 and first>=(select max(first) from main.names where first<=?1) order by first",-1,&s,nil)==SQLITE_OK,let s else{return}
        let copy=unsafeBitCast(-1,to:sqlite3_destructor_type.self)
        sqlite3_bind_text(s,1,from,-1,copy);sqlite3_bind_text(s,2,to,-1,copy)
        while sqlite3_step(s)==SQLITE_ROW {
            let first=Self.text(s,0);if unpacked.contains(first) {continue}
            if let b=sqlite3_column_blob(s,2) {packs.append((first,Int(sqlite3_column_int64(s,1)),Data(bytes:b,count:Int(sqlite3_column_bytes(s,2)))))}
        }
        sqlite3_finalize(s)
        if packs.isEmpty {return}
        var names=[([UInt8],Int64)]()
        for (first,size,data) in packs {
            var out=[UInt8](repeating:0,count:400_000)
            let n=data.withUnsafeBytes{compression_decode_buffer(&out,out.count,$0.bindMemory(to:UInt8.self).baseAddress!,data.count,nil,COMPRESSION_LZMA)}
            guard n>size,size>0 else{continue}
            var last=[UInt8](),at=0,k=size
            while at<size,k+4<=n {
                let keep=Int(out[at])-1;var end=at+1;while out[end] != 0 {end+=1}
                last=Array(last.prefix(keep))+out[(at+1)..<end];at=end+1
                names.append((last,Int64(out[k])|Int64(out[k+1])<<8|Int64(out[k+2])<<16|Int64(out[k+3])<<24));k+=4
            }
            unpacked.insert(first)
        }
        for d in [db,full] {
            var i:OpaquePointer?
            sqlite3_exec(d,"begin",nil,nil,nil)
            if sqlite3_prepare_v2(d,"insert or ignore into temp.names values(?,?)",-1,&i,nil)==SQLITE_OK,let i {
                for (n,p) in names {
                    n.withUnsafeBytes{_=sqlite3_bind_text(i,1,$0.bindMemory(to:CChar.self).baseAddress,Int32(n.count),copy)}
                    sqlite3_bind_int64(i,2,p);sqlite3_step(i);sqlite3_reset(i)
                }
                sqlite3_finalize(i)
            }
            sqlite3_exec(d,"commit",nil,nil,nil)
        }
    }
    private func rows(_ sql:String,_ values:[String],_ read:(OpaquePointer)->Void) {
        if sql.contains(" from name ") {open(values,sql.contains("name>"))}
        var s:OpaquePointer?
        guard sqlite3_prepare_v2(wide ? full:db,sql,-1,&s,nil)==SQLITE_OK,let s else{return}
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
        // "Orwell's" is Orwell. Counted as another name, it threw out a right answer about 1984.
        let t=t.replacingOccurrences(of:#"['’]s\b"#,with:"",options:.regularExpression)
        return Set(evidence(t.applyingTransform(.toLatin,reverse:false)?.precomposedStringWithCompatibilityMapping ?? t).map{small[$0] ?? $0})
    }
    /// "Thornwick syndrome is a rare neurological condition" names nobody, so its plain words have to recur instead.
    nonisolated static func gist(_ question:String,_ answer:String)->Set<String> {
        let asked=Set(words(question))
        let first=sentences(answer).first ?? answer
        let plain=Set(words(first).filter{$0.count>4 && !filler.contains($0) && !asked.contains($0) && !["known","called","typically","often","usually","considered","which","characterized","associated","commonly"].contains($0)})
        // "Arrays start at index 0" was checked by its word "starts", and never by its 0.
        let telling=plain.filter{w in !asked.contains{$0.count>3 && (w.hasPrefix($0) || $0.hasPrefix(w))}}.union(figures(first).subtracting(figures(question)))
        return telling.isEmpty ? plain:telling
    }
    /// The page named Travis Kelce beside Mahomes, and he became the wife. A relative needs a line that says so.
    nonisolated static func related(_ question:String,_ answer:String,_ notes:[String])->Bool {
        let kin:[(String,String)]=[(#"\b(?:wife|husband|spouse|married to|fianc[eé]e?)\b"#,#"\b(?:wife|husband|spouses?|married|marry|marriage|wed|wedding|proposed|engaged|fianc[eé]e?)\b"#),(#"\b(?:girlfriend|boyfriend|dating)\b"#,#"\b(?:girlfriend|boyfriend|dating|dated|relationship|partner|married|engaged|love interest)\b"#),(#"\b(?:brothers?|sisters?|siblings?)\b"#,#"\b(?:brothers?|sisters?|siblings?|relatives|twin)\b"#),(#"\b(?:mother|father|mom|dad|parents?)\b"#,#"\b(?:mother|father|parents?|son of|daughter of|born to|raised by)\b"#),(#"\b(?:sons?|daughters?|kids?|children)\b"#,#"\b(?:sons?|daughters?|child|children|father|mother|parents?)\b"#)]
        guard let line=kin.first(where:{has(question,$0.0)})?.1 else{return true}
        let told=notes.flatMap{$0.components(separatedBy:" | ")}.flatMap(sentences).filter{has($0,line)}.map{Set(evidence($0))}
        // "Sam Altman is married to Oliver. Dario Amodei is married to Camilla." One good sentence is enough; the first may be about someone else.
        let named=sentences(answer).map{Set(evidence($0)).subtracting(evidence(question)).subtracting(notes.first.map(evidence) ?? [])}.filter{!$0.isEmpty}
        return named.isEmpty || named.contains{names in told.contains{!names.isDisjoint(with:$0)}}
    }
    nonisolated static func teaming(_ question:String)->Bool {has(question,#"\b(?:teammates?|play(?:ed|ing|s)? (?:\w+ ){0,3}(?:with|together|alongside)|(?:same|share[ds]? an?) (?:team|school|college|university|company|club)|(?:go|went|study|studied|work|works|worked) (?:\w+ ){0,3}(?:with|together))\b"#)}
    /// Whether two people were ever at one team, school or company. The model saw both at LSU and still said no, so this is worked out here.
    nonisolated static func together(_ question:String,_ pages:[(name:String,lines:[String])],now:Int=Calendar.current.component(.year,from:.now))->(line:String,places:[String])? {
        guard pages.count==2,teaming(question) else{return nil}
        func stints(_ lines:[String])->[(place:String,from:Int?,to:Int?,team:Bool)] {
            lines.flatMap{line->[(place:String,from:Int?,to:Int?,team:Bool)] in
                let line=line.replacingOccurrences(of:"Details: ",with:"")
                guard let m=line.range(of:#"^(?:college|current team|current club|past teams|teams?\d*|clubs\d*|national team\d*|high school|education|alma mater|workplaces|employer): "#,options:.regularExpression) else{return []}
                let team = !has(line,#"^(?:education|alma mater|workplaces|employer|high school)"#),current=line.hasPrefix("current")
                return line[m.upperBound...].components(separatedBy:"; ").map{part in
                    let years=part.matches(of:#/\b(?:19|20)\d\d\b/#).compactMap{Int($0.output)}
                    let name=part.replacingOccurrences(of:#"\s*\(.*"#,with:"",options:.regularExpression).trimmingCharacters(in:.whitespaces)
                    return (name,years.first,has(part,"present") || current ? now:years.last,team)
                }
            }.filter{$0.place.count>2}
        }
        let a=stints(pages[0].lines),b=stints(pages[1].lines),pair=pages[0].name+" and "+pages[1].name
        var said=[String](),places=[String](),maybe=[String]()
        for x in a {
            for y in b where x.place.lowercased()==y.place.lowercased() && !places.contains(x.place) {
                if let f=x.from,let t=x.to,let g=y.from,let u=y.to {
                    let from=max(f,g),to=min(t,u)
                    guard from<=to,from<to || x.team else{continue}
                    said.append("\(pair) were both at \(x.place) \(from==to ? "in \(from)":"from \(from) to \(to)")\(x.team ? ", so they were teammates there":"")");places.append(x.place)
                } else if x.to != now || y.to != now {
                    // No years to compare, so it says only what is known.
                    if x.team {maybe.append(x.place)}
                } else {said.append("\(pair) are both on \(x.place) now");places.append(x.place)}
            }
        }
        if said.isEmpty,!maybe.isEmpty {return (pair+" each played for "+Set(maybe).sorted().joined(separator:" and ")+" at some point; the years are not written here.",[])}
        return said.isEmpty ? nil:(said.joined(separator:". ")+".",places)
    }
    /// "What causes the seasons" is explained in many right ways, so two tellings need not match word for word.
    nonisolated static func explains(_ q:String)->Bool {has(q,#"^\W*(?:why|explain|how (?:do|does|did|can|is|are)|what (?:causes?|caused|makes)|(?:what|whats|what['’]s) (?:is |are )?the (?:difference|differences|cause|causes|effect|effects|purpose|theme|point)|what (?:does|do) .+ (?:mean|stand for))\b"#)}
    /// "Difference between the type modifiers" opened a rock band. A page has to share a word of its name with the question, or cover most of it.
    nonisolated static func strays(_ question:String,_ found:Found)->Bool {
        let asks=Set(telling(question)).union(found.fixes.values.flatMap(words))
        guard asks.count>1,let first=found.notes.first?.source else{return false}
        // The leader of the UK is on the page of an office.
        if has(question,#"\bleader\b"#),has(first,#"(?:president|minister|chancellor|leader|king|monarchy) of"#) {return false}
        func stem(_ w:String)->String {String(w.prefix(5))}
        let title=Set(words(String(first.dropFirst(source.count))).filter{!filler.contains($0)}.map(stem)),stems=asks.map(stem)
        if stems.contains(where:title.contains) {return false}
        // "Mr beast" is MrBeast and "gta 5" is Grand Theft Auto V. Both pages were found, dropped, and the answer made up.
        let name=words(String(first.dropFirst(source.count)).components(separatedBy:" (")[0]),short=String(name.compactMap(\.first))
        if name.joined().count>4,words(question).joined().contains(name.joined()) || asks.contains(where:{$0.count>2 && short.hasPrefix($0)}) {return false}
        let page=Set(found.notes.filter{$0.source==first}.flatMap{words($0.text)}.map(stem))
        return Double(stems.filter(page.contains).count)<Double(stems.count)*0.5
    }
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
        q=q.replacingOccurrences(of:#"(?i)^\W*(?:nice|good|great|cool|not bad|ok|okay|hm+|lol|lmao|wow|bro|thanks|thank you|yo|hey|damn|dang|impressive|alright|aight|interesting|bruh|man|dude|yeah|yes|no|nah|sweet|awesome|perfect)\b[^?]{0,45}?[,.!]+\s*(?:(?:and|so|but|now|also) )?(?=(?:who|whos|what|whats|where|when|which|why|how|tell me)\b)"#,with:"",options:.regularExpression)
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
        // "O'Connell" is one name. Split in two, "Connell" was on no page and the right answer was thrown out.
        let list=sentence.replacingOccurrences(of:#"(\d),(\d{3})"#,with:"$1$2",options:.regularExpression).replacingOccurrences(of:#"\b([OD])['’](?=\p{Lu})"#,with:"$1",options:.regularExpression).split{!$0.isLetter && !$0.isNumber}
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
    /// An answer cut into sentences to check one by one. "Yes." goes with the sentence after it.
    nonisolated static func pieces(_ text:String)->[String] {
        var out=[String]()
        text.enumerateSubstrings(in:text.startIndex...,options:.bySentences){_,_,whole,_ in
            let s=String(text[whole])
            if let last=out.last,last.count<16 || has(last,#"(?:\b\p{Lu}|\b(?:Dr|Mr|Mrs|Ms|St|Jr|Sr|vs|v|Inc|Co|Ltd|No|Mt|Gen|Sen|Gov|Rep|Lt|Col|approx|c))\.[*_]*\s*$"#) {out[out.count-1]+=s} else {out.append(s)}
        }
        return out
    }
    /// Names and numbers of an added detail have to sit together in one line. "At CenturyLink Field in Seattle" and "24–10" came from two, and the game was in neither.
    nonisolated static func together(_ sentence:String,_ asked:Set<String>,_ lines:[String])->Bool {
        let parts=Set(unsupported("x "+sentence,asked).flatMap(evidence)).filter{!months.contains($0)}
        guard parts.count>1 else{return true}
        return lines.contains{l in let own=Set(evidence(l));return parts.allSatisfy{$0.first?.isNumber != true || own.contains($0)} && parts.filter{own.contains($0) || own.contains($0+"s") || own.contains(String($0.dropLast()))}.count*5>=parts.count*4}
    }
    /// "College: North Carolina" on the page is the University of North Carolina.
    nonisolated static let kinds=Set("university college school city county state river lake mount mountain island president king queen republic company".split(separator:" ").map(String.init))
    nonisolated static let months=Set("january february march april may june july august september october november december".split(separator:" ").map(String.init))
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

    /// "Is Bezos richer than Musk": "Yes, Elon Musk is richer than Jeff Bezos" means no.
    nonisolated static func righted(_ question:String,_ answer:String)->String {
        guard let q=question.range(of:#"(?i)\b(?:is|are|was|were) (?:the )?(.+?) (?:\w+er|more \w+|less \w+) than (.+?)\W*$"#,options:.regularExpression),let a=answer.range(of:#"(?i)^(?:yes|no)\b[,.]? [^.]*?\b(?:\w+er|more \w+|less \w+) than [^.]*"#,options:.regularExpression) else{return answer}
        let asked=words(String(question[q])),told=words(String(answer[a])),cut=asked.firstIndex(of:"than") ?? 0,mid=told.firstIndex(of:"than") ?? 0
        guard cut>2,mid>2,let more=told[..<mid].last(where:{$0.hasSuffix("er") || $0=="more" || $0=="less"}),asked[..<cut].contains(more),!told.contains("not"),!told.contains("isn") else{return answer}
        let left=Set(asked[1..<(cut-1)]).subtracting(filler),right=Set(asked[(cut+1)...]).subtracting(filler).subtracting(left)
        let front=Set(told[..<mid]),back=Set(told[mid...]),yes=has(answer,"^yes")
        guard !left.isEmpty,!right.isEmpty else{return answer}
        if yes,!front.isDisjoint(with:right),front.isDisjoint(with:left),!back.isDisjoint(with:left) {return "No"+answer.dropFirst(3)}
        if !yes,!front.isDisjoint(with:left),front.isDisjoint(with:right),!back.isDisjoint(with:right) {return "Yes"+answer.dropFirst(2)}
        return answer
    }
    /// Asked for a measurement, it has to give a number. "The melting point of iron is well defined below 50 GPa" gave none.
    nonisolated static func numberless(_ question:String,_ answer:String)->Bool {
        has(question,#"^\W*(?:what|whats|what's|what’s)(?: is| was)? the (?:\w+ )?(?:melting point|boiling point|freezing point|speed|height|length|population|distance|diameter|mass|density|half[- ]life|atomic (?:number|mass|weight))\b|^\W*how (?:tall|far|heavy|deep|fast|old|long|hot|cold|big|much does|many)\b"#)
            && !has(answer,#"\d|\b(?:zero|none|no|never|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|dozen|hundred|thousand|million|billion|half|once|twice)\b"#)
            // Methane's formula was "one carbon atom bonded to four hydrogen atoms", and Avogadro's number was "an exact value".
            || has(question,#"^\W*(?:what|whats|what's|what’s)(?: is| was)? the (?:\w+ )?(?:formula|equation)(?: (?:for|of)\b.*)?\W*$|^\W*(?:what|whats|what's|what’s)(?: is)? (?:the )?(?:avogadro|planck|boltzmann|faraday)\w*(?:['’]s)? (?:number|constant)\W*$"#)
                && !has(answer,#"[=₀-₉]|\d|\\frac"#)
            || has(question,#"\b(?:melting|boiling|freezing) point\b"#) && !has(answer,#"\d ?(?:°|º|K\b|C\b|F\b|degrees|kelvin)"#)
    }
    nonisolated static func figures(_ s:String)->Set<String> {Set(s.replacing(",",with:"").matches(of:#/\d+(?:\.\d+)?/#).map{String($0.output)})}
    /// A yes/no question answered with a no.
    nonisolated static func refuses(_ question:String,_ answer:String)->Bool {
        has(question,#"^\W*(?:(?:so|but|and|ok|yo|hey|wait)\W+)*(?:is|are|was|were|did|does|do|has|have|had|can|could)\b"#)
            && has(pieces(answer).first ?? "",#"^\W*no\b|\b(?:not|never)\b|n['’]t\b"#) && !has(answer,#"\bnot (?:sure|certain|aware)\b|\bdon['’]t know\b"#)
    }
    /// "Venus is the second planet from the Sun" is true, and is not the closest one.
    nonisolated static func runnerUp(_ question:String,_ answer:String)->Bool {
        let place=#"\b(?:second|third|fourth|fifth)[- ](?:most|\w+est|\w+ (?:from|to|in))\b"#
        return (extreme(question) != nil || has(question,#"\b(?:closest|nearest)\b"#)) && !has(question,#"\b(?:second|third|fourth|fifth|2nd|3rd|4th|5th)\b"#) && has(pieces(answer).first ?? "",place)
    }
    /// "The show starts at 8 pm." When the show starts is in the chat, not in an encyclopedia.
    nonisolated static func scheduled(_ question:String,_ said:[String])->Bool {
        guard has(question,#"\b(?:when|what time)\b"#) else{return false}
        let asked=Set(telling(question))
        return said.contains{has($0,#"\b\d{1,2}(?::\d\d)? ?[ap]\.?m\b"#) && !$0.contains("?") && !asked.isDisjoint(with:telling($0))}
    }
    /// Asked who, it has to name someone. "Macbeth is killed offstage during a duel" does not answer who killed him.
    nonisolated static func nameless(_ question:String,_ answer:String)->Bool {
        // "The main character in The Legend of Zelda is the protagonist" names the game and nobody in it.
        if has(question,#"^\W*(?:who|whos|who's|who’s)(?: is| was)? the (?:main|lead|title|playable|current|first|last|new|voice|\w+ (?:character|villain|singer|actor|actress))\b"#),let first=pieces(answer).first {
            let known=Set(words(question)),rest=first.replacing(#/(?:The )?\p{Lu}[\p{L}'’]+(?: \p{Lu}[\p{L}'’]+)* (?:of|and|in)(?: the)? \p{Lu}[\p{L}'’]+|The \p{Lu}[\p{L}'’]+/#){m in Set(words(String(m.output))).isDisjoint(with:known) ? String(m.output):""}
            if !rest.split(whereSeparator:{!$0.isLetter && $0 != "'" && $0 != "’"}).contains(where:{$0.first!.isUppercase && !filler.contains($0.lowercased())}) {return true}
        }
        guard has(question,#"^\W*(?:(?:so|ok|okay|and|yo|bro|hey|also|then)\W+)*who (?!is|was|are|were|am|r\b)\w+"#),answer.count<240 else{return false}
        let asked=Set(words(question)),list=answer.split{!$0.isLetter && $0 != "'" && $0 != "’"}
        return !list.dropFirst().contains{$0.first!.isUppercase && !asked.contains(words(String($0)).first ?? "") && !filler.contains($0.lowercased())} && !has(answer,#"\b(?:no ?one|nobody|people|they|the \w+s)\b"#) && list.first.map{asked.contains($0.lowercased()) || filler.contains($0.lowercased())} ?? false
    }
    /// A count given in reply to "how many" must be in a line about that thing. Ronaldo's page never gave a World Cup total, so it made one up.
    nonisolated static func counted(_ question:String,_ answer:String,_ notes:[String])->Bool {
        let asked=words(question)
        guard let at=asked.firstIndex(of:"many"),at>0,asked[at-1]=="how",let thing=asked.dropFirst(at+1).first(where:{!filler.contains($0)}) else{return true}
        let names=["zero","one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve"]
        func numbers(_ s:String)->Set<String> {Set(evidence(s.replacingOccurrences(of:#"(?i)\bonce\b"#,with:"one",options:.regularExpression).replacingOccurrences(of:#"(?i)\btwice\b"#,with:"two",options:.regularExpression)).compactMap{w in names.firstIndex(of:w).map(String.init) ?? (w.allSatisfy(\.isNumber) ? w:nil)})}
        let said=numbers(String(answer.prefix(220))).filter{!($0.count==4 && ($0.hasPrefix("19") || $0.hasPrefix("20")))}
        // A ring is a championship, and "world" alone is not a World Cup.
        let stem=["rings":"champion","ring":"champion","mvps":"mvp","kids":"child","kid":"child","people":has(question,#"\blives?\b|\bliving\b"#) ? "popul":"peop"][thing] ?? String(thing.prefix(max(4,thing.count-2)))
        // "1,496 persons died" answers how many people died.
        let deaths=has(question,#"\b(?:died?|dead|deaths?|killed|kill)\b"#)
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
            return notes.contains{has($0,counts) || said.contains("2") && has($0,name+#"[\w ]{0,12} twice\b"#) || has($0,"^(?:"+name+")s?(?: won| titles)?: (?:"+spelled+")\\b") || said.contains("1") && has($0,once)}
        }
        return said.isEmpty || notes.contains{n in !numbers(n).isDisjoint(with:said) && words(n).contains{w in w.hasPrefix(stem) || deaths && ["died","dead","death","kill","person","victim","casualt"].contains{w.hasPrefix($0)}}}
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
        return t.contains("slam") || t.contains("major") ? #"(?:grand slam|major)"#:t.contains("bowl") ? "super bowl":t.contains("cup") ? (t.contains("stanley") ? "stanley cup":"world cup"):t.contains("series") ? "world series":t.contains("ballon") ? "ballons? d['’]?or":t.contains("medal") ? "gold(?: medal)?":t.contains("mvp") ? "(?:mvp|most valuable player)":t.contains("oscar") ? "(?:oscar|academy award)":t.contains("grammy") ? "grammy":t.contains("emmy") ? "emmy":t.contains("wimbledon") ? "wimbledon":t.contains("heisman") ? "heisman":t.contains("pulitzer") ? "pulitzer":t.contains("nobel") ? "nobel":#"(?:(?:nba |wnba |nfl |super bowl |world series |stanley cup )(?:champion|ring|title)|world (?:[\w'’-]+ )?championship|drivers['’]? championship)"#
    }
    /// The lines of a page that count the title asked about, so the model reads the total instead of guessing it.
    nonisolated private static func number(_ w:String)->Int? {Int(w) ?? ["one","two","three","four","five","six","seven","eight","nine","ten","eleven","twelve"].firstIndex(of:w.lowercased()).map{$0+1}}
    /// The total itself, when the page says this person won that many. Shown "23 major titles", it still said 22.
    nonisolated static func total(_ question:String,_ name:String,_ lines:[String])->Int? {
        guard let title=titles(question),!has(title,"medal"),has(question,#"\b(?:won|win|have|has|got|get)\b"#),let last=words(name.components(separatedBy:" (")[0]).last else{return nil}
        let own=lines.filter{l in l.hasPrefix("highlights: ") || l.hasPrefix("awards: ") || has(l,"^(?:he|she|"+NSRegularExpression.escapedPattern(for:last)+#"|\w+ "#+NSRegularExpression.escapedPattern(for:last)+#")\b[^.;]*\b(?:won|has|holds)\b"#) && !has(l,#"\b(?:record of|behind|after|tied|surpass\w*|another|doubles)\b"#)}
        let count=#"\b(\d{1,2}|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)(?:×|x|-time)?\W+(?:(?!for|at|in|of)[\w’'-]+ ){0,3}"#+honour(title)+#"\b(?!(?: \w+)? (?:appear|start|final|game|record|nominat|touchdown|pass))"#
        let found=own.compactMap{l in l.range(of:count,options:[.regularExpression,.caseInsensitive]).flatMap{m in l[m].range(of:#"^(?:\d+|[a-zA-Z]+)"#,options:.regularExpression).flatMap{number(String(l[m][$0]))}}}
        return found.max()
    }
    /// "What happened to Oswald" is how it ended. Without that line he went to the electric chair.
    nonisolated static func fate(_ question:String,_ lines:[String])->[String] {
        // Roblox was "developed in 2004, and released to the public in 2006", and only 2004 was found.
        if has(question,#"\bwhen (?:did|does|was|were)\b.*\b(?:come out|came out|released?|launch(?:ed)?)\b"#) {
            return Array(lines.prefix(25).filter{has($0,#"\b(?:released|launched|premiered|debuted|published|came out|release date|unveiled)\b[^.;]*\b(?:19|20)\d\d\b"#)}.prefix(2).map{String($0.prefix(300))})
        }
        guard has(question,#"\bwhat(?:['’]?s| is| was)? happen(?:ed|s) to\b|\bhow did\b.*\bdie\b"#) else{return []}
        let told=lines.prefix(25).filter{has($0,#"\b(?:was|were|been|being) (?:\w+ ){0,2}(?:murdered|killed|executed|assassinated|hanged|beheaded|shot|sentenced|imprisoned|exiled|dissolved|destroyed)\b|\b(?:died|disappeared|bankrupt\w*|collapsed|sank)\b"#)}
        return Array(told.prefix(3).map{String($0.prefix(300))})+lines.filter{$0.hasPrefix("death cause: ") || $0.hasPrefix("death place: ") || $0.hasPrefix("death date: ")}
    }
    /// "Who has the most rings" was answered with a man who has six. The page has to say it is the most.
    nonisolated static func extreme(_ question:String)->String? {
        guard !has(question,#"\bhow (?:many|much|long|old|tall|big|far)\b|\bat most\b"#) else{return nil}
        let pairs=[(#"\b(?:the most|most)\b"#,#"\b(?:most|record|all[- ]time|highest|more \w+ than)\b"#),(#"\b(?:largest|biggest)\b"#,#"\b(?:largest|biggest|greatest|record)\b"#),(#"\b(?:tallest|highest)\b"#,#"\b(?:tallest|highest|greatest|record)\b"#),(#"\b(?:newest|latest)\b"#,#"\b(?:newest|latest|current|most recent)\b"#),(#"\bhottest\b"#,#"\b(?:hottest|highest|warmest|record)\b"#)]
        // "Most rings" was backed by a line about the most points.
        if let m=question.range(of:#"(?i)\bmost (?:\p{L}+ ){0,2}?(?!(?:nba|nfl|mlb|nhl|fifa|the|all|time|career|in|of|by)\b)\p{L}{3,}"#,options:.regularExpression),let noun=words(String(question[m])).last,!["popular","famous","expensive","common","spoken","populated","populous","watched","important","powerful","recent"].contains(noun) {
            let same=([noun]+(similar[noun] ?? [])).map{NSRegularExpression.escapedPattern(for:String($0.prefix(max(3,$0.count-1))))}
            return "^(?=.*\\b(?:"+same.joined(separator:"|")+")).*"+pairs[0].1
        }
        if let p=pairs.first(where:{has(question,$0.0)}) {return p.1}
        return question.range(of:#"(?i)\b(?:old|young|small|short|long|deep|fast|slow|cold|rich|poor|heavi|strong|dead|wid)(?:li)?est\b"#,options:.regularExpression).map{"\\b"+question[$0].lowercased()+"\\b"}
    }
    /// Who does it now, who took the record, who was convicted. "Who hosts Jeopardy" got the host who died, from a page that names the new one.
    nonisolated static func latest(_ question:String,_ lines:[String])->[String] {
        func year(_ l:String)->Int {words(l).compactMap{$0.count==4 ? Int($0):nil}.filter{$0>1900 && $0<2100}.max() ?? 0}
        func newest(_ all:[String],_ n:Int)->[String] {Array(all.enumerated().sorted{(year($0.1),-$0.0)>(year($1.1),-$1.0)}.map{String($0.1.prefix(300))}.prefix(n))}
        if has(question,#"^\W*who (?:killed|murdered|shot|assassinated)\b"#) {return newest(lines.filter{has($0,#"\b(?:convicted|sentenced|charged with|killed by|shot by|murdered by|assassinated by|confessed)\b"#)},3)}
        if has(question,#"\b(?:the most|record|all[- ]time)\b"#) {return newest(lines.filter{has($0,#"\b(?:record|all[- ]time|most|leading)\b.*\b(?:until|surpass\w+|overtak\w+|overtook|broken by|passed by)\b"#)},2)}
        if has(question,#"\b(?:newest|latest)\b"#) {return Array(lines.filter{has($0,#"\bcurrent (?:line-?up|models?|generation|version|flagship)\b|\blatest (?:release|version|model)\b"#)}.prefix(2).map{String($0.prefix(420))})}
        guard let m=question.range(of:#"(?i)^\W*(?:who|whos|who's|who’s) (?:(?:is |are )?(?:the )?(?:current |new )?(?:head )?(host|coach|manager|captain|ceo|owner|president|leader|boss|chairman|mayor|governor|quarterback)|(host|coach|own|run|lead|manage)s)\b"#,options:.regularExpression) else{return []}
        let role=words(String(question[m])).last!,stem=["ceo":"chief executive"][role] ?? String(role.hasSuffix("s") ? role.dropLast():Substring(role))
        let told=lines.filter{has($0,"^(?:head )?(?:"+stem+"|"+role+#")(?:es)?: [^;]+$"#)}
        if !told.isEmpty {return Array(told.prefix(1))}
        return newest(lines.filter{year($0)>=2023 && has($0,#"\b"#+stem) && has($0,#"\b(?:since|became|becom\w+|named|appointed|took over|succe\w+|assum\w+|replac\w+|hired|bought|acquir\w+|elected)\b"#)},2)
    }
    /// The line that says outright which one is the highest or biggest.
    nonisolated static func topmost(_ question:String,_ lines:[String])->[String] {
        func plain(_ t:String)->String {t.lowercased().replacingOccurrences(of:"-",with:" ")}
        guard let r=plain(question).range(of:#"(?<=^what is the |^whats the |^what's the |^what was the |^which is the |^who is the )(?:most \w+|\w+est)(?: \w+ing)?\b"#,options:.regularExpression) else{return []}
        let most=String(plain(question)[r])
        return Array(lines.filter{has(plain($0),#"\b(?:is|are|was|remains) (?:also |still |currently )?(?:the |earth's |the world's )"#+NSRegularExpression.escapedPattern(for:most)+#"\b"#)}.prefix(3).map{String($0.prefix(300))})
    }
    nonisolated static func tally(_ question:String,_ lines:[String])->[String] {
        guard let title=titles(question) else{return []}
        // "How many World Cups did he make it to" needs the lines about playing in them.
        if !has(question,#"\b(?:won|win|have|has|got|get)\b"#) {return Array(lines.filter{has($0,#"\b(?:19|20)\d\d [^.;]{0,30}"#+honour(title)) || has($0,#"\b(?:first|second|third|fourth|fifth|sixth|\d+(?:st|nd|rd|th)|one|two|three|four|five|six|seven|consecutive|appear\w*) [^.;]{0,30}"#+honour(title))}.prefix(8).map{String($0.prefix(220))})}
        // "The first to score at five World Cups" is not winning five.
        let count=#"(?<!\bat )(?<!\bin )(?<!\bto )(?<!\bacross )(?<!\bfor )\b(?:\d{1,2}|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)(?:×|x|-time)?\W+(?:[\w’'-]+ ){0,3}"#+honour(title)
        let once=honour(title)+#"(?: champion)?s? \((?:\d{4}|[XVIL]+)|\b(?:won|win|winning) (?:the |his |her |a |\d{4} |fifa ){0,3}"#+honour(title)
        let listed="^(?:"+honour(title)+#")s?(?: won| titles| best)?:.*\d"#
        // "The first person to win a Nobel Prize twice" is two, and her 23rd title outranks the line that says 22.
        let again=honour(title)+#"[\w ]{0,12} (?:twice|(?:three|four|five) times)\b"#
        func most(_ l:String)->Int {has(l,again) ? 2:l.range(of:count,options:[.regularExpression,.caseInsensitive]).flatMap{m in l[m].range(of:#"^\w+?(?=\W|x )"#,options:.regularExpression).flatMap{Self.number(String(l[m][$0]))}} ?? 0}
        let hits=lines.filter{has($0,count) || has($0,again) || has($0,once) || has($0,listed)}
        let top=hits.max{most($0)<most($1)}.map{t in most(t)>1 ? [t]:[]} ?? []
        return Array((top+hits.filter{!top.contains($0)}).prefix(2).map{String($0.prefix(400))})
    }
    /// A long page with no line about winning the title asked about. Then the count is zero, not a guess.
    nonisolated static func none(_ question:String,_ lines:[String])->Bool {
        guard let title=titles(question),has(question,#"\b(?:won|win|have|has|got)\W*$"#),lines.count>40,lines.contains(where:{$0.hasPrefix("birth date") || $0.hasPrefix("birth place") || $0.hasPrefix("stadium: ") || $0.hasPrefix("arena: ")}) else{return false}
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
        // Kennedy was 46 and it said 45: it took the years apart and forgot the birthday.
        if has(question,#"\bhow old (?:was|were)\b.*\b(?:died?|death|killed|shot|assassinated|murdered|executed)\b|\b(?:what|which) age (?:did|was)\b.*\b(?:die|death)\b"#),let lead=notes.first {
            let day=#"(?:\d{1,2} )?(?:January|February|March|April|May|June|July|August|September|October|November|December)(?: \d{1,2},)? \d{4}"#,f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX")
            guard let r=lead.range(of:day+#"[^()–-]{0,60}[–-] ?(?:c\. )?"#+day,options:.regularExpression) else{return nil}
            let both=String(lead[r]),dates=try! NSRegularExpression(pattern:day).matches(in:both,range:NSRange(both.startIndex...,in:both)).compactMap{m->Date? in
                for style in ["MMMM d, yyyy","d MMMM yyyy"] {f.dateFormat=style;if let d=f.date(from:String(both[Range(m.range,in:both)!])) {return d}}
                return nil
            }
            guard dates.count==2,let n=Calendar(identifier:.gregorian).dateComponents([.year],from:dates[0],to:dates[1]).year,(0..<120).contains(n) else{return nil}
            return "\(n) years old at death"
        }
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
    nonisolated static func ages(_ question:String,_ notes:[Passage],now:Date=Date())->String? {
        var seen=[String]()
        for n in notes where !seen.contains(n.source) {seen.append(n.source)}
        guard has(question,#"\bhow old are\b|\bages\b"#),seen.count>1 else{return age(question,notes.map(\.text),now:now)}
        let all=seen.compactMap{s in age(question,notes.filter{$0.source==s && has($0.text,#"\bborn\b"#)}.map(\.text),now:now).map{String(s.dropFirst(source.count))+", "+$0}}
        return all.isEmpty ? nil:all.joined(separator:"; ")
    }
    /// When someone lived, from their fact box or the brackets after their name. Years BC are negative.
    nonisolated static func life(_ texts:[String])->(born:Int,died:Int?)? {
        func year(_ t:String,last:Bool=false)->Int? {
            let r=last ? t.range(of:#"\b\d{2,4}\b(?=[^\d]*$)"#,options:.regularExpression):t.range(of:#"\b\d{3,4}\b|\b\d{1,3}(?= ?BC)"#,options:.regularExpression)
            guard let r,let n=Int(t[r]) else{return nil}
            return has(t,#"\bBCE?\b"#) ? -n:n
        }
        var born:Int?,died:Int?
        for t in texts {
            for part in t.replacingOccurrences(of:"Details: ",with:"").components(separatedBy:" | ") {
                if born==nil,part.hasPrefix("birth date: ") {born=year(part)}
                if died==nil,part.hasPrefix("death date: ") {died=year(part)}
            }
        }
        if born==nil,let lead=texts.first,let open=lead.range(of:#"\([^)]*\d{2,4}[^)]*\)"#,options:.regularExpression) {
            let inside=String(lead[open])
            if has(inside,#"\bborn\b"#) {born=year(inside)} else if let dash=inside.range(of:#" ?[–-] ?"#,options:.regularExpression),let b=year(String(inside[..<dash.lowerBound])+(has(inside,#"\bBCE?\b"#) && !has(inside,#"\bAD\b"#) ? " BC":"")),let d=year(String(inside[dash.upperBound...]),last:true) {born=b;died=d}
        }
        // Some leads lost their dates: "Isaac Newton was born on Christmas Day, 25 December 1642".
        if born==nil,let told=texts.first(where:{has($0,#"\bwas born\b[^.]*\b\d{4}\b"#)}),let r=told.range(of:#"\bwas born\b[^.]*"#,options:.regularExpression) {born=year(String(told[r]))}
        if born != nil,died==nil,let told=texts.first(where:{has($0,#"^(?:\w+[ ,]){0,5}died\b[^.]*\b\d{4}\b"#)}),let r=told.range(of:#"\bdied\b[^.]*"#,options:.regularExpression) {died=year(String(told[r]))}
        guard let born,died.map({$0>=born && $0-born<120}) ?? true else{return nil}
        return (born,died)
    }
    /// Who is older and whether two lives overlapped. Given both birth years, the model still said Beethoven was older than Mozart.
    nonisolated static func lives(_ question:String,_ pages:[(name:String,lines:[String])],now:Int=Calendar.current.component(.year,from:.now))->String? {
        guard pages.count==2,has(question,#"\b(?:older|younger|oldest|youngest|born (?:first|before|after)|alive|same time|same era|contemporar\w+|met|meet|know|knew|live[ds]?|fight|fought|how old)\b"#),true else{return nil}
        // "How old was she when she wrote it": one side is a person, the other has a year.
        if has(question,#"\bhow old\b.*\bwhen\b"#) {
            let lived=pages.map{life($0.lines)}
            guard let who=lived.firstIndex(where:{$0 != nil}),lived[1-who]==nil,let born=lived[who]?.born,let lead=pages[1-who].lines.first,let r=lead.range(of:#"\b1\d{3}\b|\b20\d\d\b"#,options:.regularExpression),let year=Int(lead[r]),year-born>4,year-born<110 else{return nil}
            return "\(pages[who].name) was born in \(born). \(pages[1-who].name) dates from \(year). So \(pages[who].name) was \(year-born-1) or \(year-born) in \(year)."
        }
        guard let a=life(pages[0].lines),let b=life(pages[1].lines) else{return nil}
        // "Was Einstein alive when JFK was president": it wrote down 1955 and 1961 and still said yes.
        if has(question,#"\balive\b.*\b(?:when|while|during)\b.*\b(?:president|prime minister|king|queen|emperor|pope|office)\b"#),let start=pages[1].lines.compactMap({l in l.range(of:#"(?i)^(?:term start|reign)[^:]*:.*?\b(\d{4})\b"#,options:.regularExpression).flatMap{Int(l[$0].suffix(4))}}).first {
            guard let died=a.died else{return "\(pages[0].name) is still alive, and \(pages[1].name) took office in \(start). So yes."}
            return "\(pages[0].name) died in \(died) and \(pages[1].name) took office in \(start). So \(died<start ? "no, \(pages[0].name) had already died":"yes, \(pages[0].name) was alive then")."
        }
        func y(_ n:Int)->String {n<0 ? "\(-n) BC":"\(n)"}
        func span(_ name:String,_ l:(born:Int,died:Int?))->String {name+" was born in "+y(l.born)+(l.died.map{" and died in "+y($0)} ?? "")}
        var out=span(pages[0].name,a)+". "+span(pages[1].name,b)+"."
        if a.born != b.born {out+=" So \(a.born<b.born ? pages[0].name:pages[1].name) is older by \(abs(a.born-b.born)) years."}
        // No death date for someone born long ago means it is missing, not that they live.
        if let old=[a,b].first(where:{$0.died==nil && now-$0.born>115}) {return max(a.born,b.born)-old.born>115 ? out+" They were never alive at the same time.":out}
        let from=max(a.born,b.born),to=min(a.died ?? now,b.died ?? now)
        out+=to<from ? " They were never alive at the same time.":" Both were alive from \(y(from)) to \(y(to))\(to-from<16 ? ", when the younger one was still a child":"")."
        return out
    }
    private static let events=#"\b(?:massacre|protests?|disaster|attacks?|bombings?|shootings?|crisis|war|battle|uprising|riots?|fire|earthquake|accident|explosion|incident|siege|hurricane|flood|eruption|sinking|collapse|revolution|assassination|genocide|crash)\b"#
    /// The two sizes, and how far apart they are. Left to subtract, the model said Russia is 9.3 million km² bigger than Canada; it is 7.1.
    nonisolated static func gap(_ question:String,_ pages:[(name:String,lines:[String])])->String? {
        guard pages.count==2,has(question,#"\b(?:\w+er|more|less|most|times|difference)\b"#) else{return nil}
        let kinds:[(String,String,String)]=[(#"bigger|larger|smaller|size|area"#,#"^area(?: total)? km2: "#,"km²"),(#"populat\w+|populous|people"#,#"^population estimate: "#,"people"),(#"taller|higher|shorter"#,#"^(?:elevation m|height m|tip|height): "#,""),(#"moons"#,#"^satellites: "#,"moons")]
        guard let kind=kinds.first(where:{has(question,#"\b(?:"#+$0.0+#")\b"#)}) else{return nil}
        // Whole numbers with nothing beside them but their own unit, so both sides are in the same one.
        func size(_ lines:[String])->(n:Double,unit:String)? {
            for l in lines {
                guard let r=l.range(of:kind.1,options:.regularExpression) else{continue}
                let v=String(l[r.upperBound...])
                guard let m=v.range(of:#"^\d[\d,]*(?:\.\d+)?"#,options:.regularExpression),let n=Double(v[m].replacingOccurrences(of:",",with:"")),n>0 else{continue}
                let unit=v[m.upperBound...].trimmingCharacters(in:.whitespaces).prefix{$0.isLetter || $0.isNumber}
                let label=String(l[..<r.upperBound])
                if kind.2.isEmpty {if unit.isEmpty && !label.contains(" m:") && !label.contains(" km:") || unit=="ft" {continue};return (n,unit.isEmpty ? (label.contains(" km:") ? "km":"m"):String(unit))}
                return (n,kind.2)
            }
            return nil
        }
        guard let a=size(pages[0].lines),let b=size(pages[1].lines),a.unit==b.unit else{return nil}
        func said(_ n:Double)->String {let f=NumberFormatter();f.numberStyle = .decimal;f.maximumFractionDigits=n<100 ? 2:0;f.locale=Locale(identifier:"en_US");return f.string(from:NSNumber(value:n)) ?? "\(n)"}
        let more=a.n>=b.n ? pages[0].name:pages[1].name,ratio=max(a.n,b.n)/min(a.n,b.n)
        return "\(pages[0].name): \(said(a.n)) \(a.unit). \(pages[1].name): \(said(b.n)) \(b.unit). "+(a.n==b.n ? "They are equal.":"\(more) has more, by \(said(abs(a.n-b.n))) \(a.unit), which is \(String(format:"%.1f",ratio)) times as much.")
    }
    /// Pages the model named for a question, checked against what is really here. Matching words alone opened a list of journals for "how do vaccines work" and got the page right 43 times in 60. With these it was 57.
    func proposed(_ reply:String,_ question:String="")->[(id:Int64,title:String)] {
        var out=[(id:Int64,title:String)]()
        for line in reply.components(separatedBy:"\n").prefix(4) {
            let name=line.replacingOccurrences(of:#"^\W*\d+[.)]\s*|^\s*[-*•]\s*"#,with:"",options:.regularExpression).trimmingCharacters(in:CharacterSet(charactersIn:" *\"“”"))
            if name.isEmpty {continue}
            let bare=Self.words(name.components(separatedBy:" (")[0].replacingOccurrences(of:"(?i)^the ",with:"",options:.regularExpression)).joined(separator:" ")
            // "Mole (chemistry)" is the unit, not a list of comic characters.
            let hint=name.range(of:#"\(([^)]+)\)"#,options:.regularExpression).map{Self.telling(String(name[$0]))} ?? []
            // "12", offered for a sum, opened the film censors.
            if Int(bare) != nil {continue}
            let topic=Self.telling(question).filter{!bare.contains($0)}
            var page:(id:Int64,title:String)?,top=0.0,at=0.0
            var same=[(id:Int64,title:String)](),fame=[Int64:Double]()
            rows("select id,title,links from name join page on id=page where name=? order by links desc limit 8",[bare]){same.append((sqlite3_column_int64($0,0),Self.text($0,1)));fame[sqlite3_column_int64($0,0)]=sqlite3_column_double($0,2)}
            // "List of highest-grossing films in the world" has no "in the world" here.
            var short=bare.split(separator:" ")
            while same.isEmpty,short.count>2 {
                short.removeLast()
                rows("select id,title from name join page on id=page where name=? order by links desc limit 8",[short.joined(separator:" ")]){same.append((sqlite3_column_int64($0,0),Self.text($0,1)))}
            }
            for one in same {
                at+=1
                let about=hint.isEmpty ? []:Self.words(one.title+" "+opening(one.id)),fits=hint.contains{h in about.contains{$0.prefix(5)==h.prefix(5)}}
                // "Closest planet to the sun" means Mercury the planet. It opened the metal.
                let near=same.count>1 && hint.isEmpty && !topic.isEmpty ? Set(Self.words(one.title+" "+opening(one.id))).intersection(topic).count:0
                // "Napoleon Bonaparte (police officer)" has the full name, and is not the one people mean.
                let dwarfed=one.title.contains(" (") && !fits && near==0 && (fame[one.id] ?? 0)*50<(fame[same[0].id] ?? 0)
                let points=(one.title==name ? 4:0)+(Self.words(one.title.components(separatedBy:" (")[0]).joined(separator:" ")==bare && !dwarfed ? 2:0)+(fits ? 2:0)+(Self.has(one.title,"^List of") && !Self.has(name,"^List of") ? -4:0)+Double(near)*1.5+1.5-at*0.1
                if points>top {top=points;page=one}
            }
            if !hint.isEmpty,top<3 {page=nil}
            if let page,!out.contains(where:{$0.id==page.id}) {out.append(page)}
        }
        return out
    }
    /// The lines of one page that speak to the question, after its first sentence.
    /// The lines on these pages closest to one sentence of an answer, to check it against.
    func backing(_ sentence:String,_ titles:[String],most:Int=4,saying:String?=nil)->[String] {
        let wanted=Set(Self.telling(sentence)).map{w in (([w]+(Self.similar[w] ?? [])).map{String($0.prefix(max(4,$0.count-2)))},max(1,18-log2(Double(1+count(w)))))}
        var all=[(Double,String)]()
        for (k,title) in titles.enumerated() {
            for l in lines(title) where l.count<600 && (saying.map{Self.has(l,$0)} ?? true) {
                let own=Self.words(l)
                let s=wanted.reduce(0){sum,w in sum+(own.contains{o in w.0.contains{o.hasPrefix($0)}} ? w.1:0)}
                if s>0 {all.append((s/(1+Double(own.count)/60)-Double(k)*2,l))}
            }
        }
        return all.sorted{$0.0>$1.0}.map{String($0.1.prefix(420))}.reduce(into:[String]()){if $0.count<most,!$0.contains($1) {$0.append($1)}}
    }
    func reading(_ page:(id:Int64,title:String),_ question:String,most:Int)->[Passage] {
        let asked=Self.telling(question).filter{!Self.words(page.title).contains($0)},parts=read(page.id)
        func stems(_ w:String)->[String] {([w]+(Self.similar[w] ?? [])).map{String($0.prefix(max(4,$0.count-2)))}}
        let wanted=asked.map{(stems($0),max(1,18-log2(Double(1+count($0)))))}
        // "Spiderman" is "Spider-Man" on the page.
        func score(_ t:String)->Double {let split=Self.words(t),own=split+zip(split,split.dropFirst()).map{$0+$1};return wanted.reduce(0){sum,w in sum+(own.contains{o in w.0.contains{o.hasPrefix($0)}} ? w.1:0)}}
        // It has to be about what was asked: half of the telling words are somewhere on it.
        let everything=Self.words(page.title+" "+parts.map(\.body).joined(separator:" "))
        let all=Self.telling(question),met=all.filter{w in stems(w).contains{s in everything.contains{$0.hasPrefix(s)}}}.count
        guard met*2>=all.count else{return []}
        var out=[Passage]()
        func add(_ t:String) {if !out.contains(where:{$0.text==t}) {out.append(Passage(source:Self.source+page.title,text:t))}}
        if let lead=parts.first(where:{$0.lead}) {for s in Self.sentences(lead.body).prefix(2) {add(String(s.prefix(360)))}}
        if let box=parts.first(where:{$0.kind == .fact})?.body.components(separatedBy:" | ") {
            let hits=box.filter{score($0)>0},rest=box.filter{!hits.contains($0)}
            add("Details: "+(hits.prefix(6)+rest.prefix(max(0,8-hits.count))).joined(separator:" | ").prefix(420))
        }
        for (_,t) in parts.filter({$0.kind != .fact}).flatMap({Self.sentences($0.body)}).map({(score($0),$0)}).filter({$0.0>0}).sorted(by:{$0.0>$1.0}).prefix(most) {add(String(t.prefix(360)))}
        return out
    }
    /// The first sentence of a page.
    func opening(_ id:Int64)->String {read(id).first{$0.lead}.flatMap{Self.sentences($0.body).first} ?? ""}
    /// The book, film or play a question is about. "Who wrote 1984" opened the year, where an album by Van Halen came out.
    func work(_ question:String)->Found? {
        guard let r=question.range(of:#"(?i)\b(?:who (?:wrote|directed|authored)|author of|director of|what happens (?:in|at the end of)|(?:plot|ending|synopsis) of|how (?:does|did)|(?:what|whats|what['’]s)(?: is| was)?(?: the (?:plot|ending|synopsis|story) of)?) (.+?)(?: (?:about|end|finish|ends?))?\W*$"#,options:.regularExpression),
              Self.has(question,#"\bwho (?:wrote|directed|authored)\b|\b(?:author|director|plot|ending|synopsis) of\b|\bwhat happens (?:in|at)\b|\bhow (?:does|did) .+ (?:end|finish)\W*$|\babout\W*$"#) else{return nil}
        var name=String(question[r]).replacingOccurrences(of:#"(?i)^(?:who (?:wrote|directed|authored)|author of|director of|what happens (?:in|at the end of)|(?:plot|ending|synopsis) of|how (?:does|did)|(?:what|whats|what['’]s)(?: is| was)?(?: the (?:plot|ending|synopsis|story) of)?) |(?: about| end| finish)?\W*$"#,with:"",options:.regularExpression)
        name=Self.words(name.replacingOccurrences(of:#"(?i)^(?:the )?(?:book|movie|film|novel|play|story) (?=\S)|(?<=\S) (?:book|movie|film|novel|play)$"#,with:"",options:.regularExpression)).joined(separator:" ")
        guard !name.isEmpty else{return nil}
        let made=Self.has(question,#"\bdirect"#) ? #"^director: "#:Self.has(question,#"\bwrote\b|\bauthor"#) ? #"^(?:author|writer|writers|written by|playwright): "#:#"^(?:author|writer|director|creator|writers|playwright|screenplay|starring): "#
        var ids=[(id:Int64,title:String)]()
        rows("select id,title from name join page on id=page where name=? and links>150 order by links desc limit 8",[name]){ids.append((sqlite3_column_int64($0,0),Self.text($0,1)))}
        guard let page=ids.first(where:{(read($0.id).first{$0.kind == .fact}?.body ?? "").components(separatedBy:" | ").contains{Self.has($0,made)}}) else{return nil}
        var out=Found()
        let text=read(page.id)
        for t in (text.first{$0.lead}.map{Array(Self.sentences($0.body).prefix(3))} ?? [])+(text.first{$0.kind == .fact}.map{["Details: "+$0.body.prefix(500)]} ?? []) {out.notes.append(Passage(source:Self.source+page.title,text:t));out.evidence.formUnion(Self.evidence(t))}
        return out
    }
    /// How a story goes, from the plot section of its page. From memory, it had Romeo kill Mercutio.
    func plot(_ question:String,_ found:Found)->Found {
        guard Self.has(question,#"\b(?:plot|synopsis|storyline)\b|\bhow (?:does|did|do) .+ (?:end|finish)\b|\bwhat happens\b|\bending\b|^\W*(?:what|whats|what['’]s)\b.+\babout\W*$"#),let source=found.notes.first?.source else{return found}
        let all=lines(String(source.dropFirst(Self.source.count))),head=#"^(?:Synopsis|Plot|Plot summary|Summary|Premise|Story|Plot synopsis)\b[^:]{0,20}: "#
        guard let start=all.firstIndex(where:{Self.has($0,head)}) else{return found}
        let rest=all[(start+1)...].prefix{!Self.has($0,#"^[A-Z][\w ,'’&-]{2,45}: "#)},story=[all[start].replacingOccurrences(of:head,with:"",options:.regularExpression)]+rest
        let told=Self.has(question,#"\b(?:end|ends|ending|finish)\b"#) ? Array(story.suffix(8)):Array(story.prefix(12))
        var out=found;out.notes=Array(found.notes.filter{$0.source==source}.prefix(2))+told.map{Passage(source:source,text:$0)}
        for t in told {out.evidence.formUnion(Self.evidence(t))}
        return out
    }
    /// Every line of a page, to check a count the short notes left out.
    /// "Why is the pope Italian": who holds the job today, and what their own page says first. Memory still had the pope as an Italian.
    func holder(_ q:String)->(name:String,lines:[String])? {
        guard let r=q.range(of:#"(?i)\bwhy (?:is|does) the (?:current )?(?=(?:pope|king|queen|monarch|emperor|president|prime minister|chancellor|governor|mayor|vice president)\b)"#,options:.regularExpression) else{return nil}
        let job=q[r.upperBound...].split(separator:" ").dropLast().joined(separator:" ")
        for n in find("who is the "+(job.isEmpty ? String(q[r.upperBound...]):job)).notes {
            for p in [#"(?<=(?<!first )\bincumbent: )[^|;(]+"#,#"(?<=\b[Cc]urrent (?:pope|king|queen|monarch|emperor|president|governor|mayor) is )\p{Lu}[\p{L}.'’-]*(?: \p{Lu}[\p{L}.'’-]*)*"#] {
                guard let m=n.text.range(of:p,options:.regularExpression) else{continue}
                let name=n.text[m].trimmingCharacters(in:.whitespaces)
                for t in [name,"Pope "+name] {let l=lines(t);if !l.isEmpty {return (name,Array(l.prefix(3))+l.filter{Self.has($0,#"^(?:birth place|nationality|citizenship|party|spouse|religion): "#)})}}
            }
        }
        return nil
    }
    /// "Wembanyama's" was read as the name "wembanyamas", and nobody has that name.
    func owned(_ q:String)->String {
        var out=q
        for m in q.matches(of:#/([\p{L}-]{4,})['’]s\b/#).reversed() {
            let w=m.output.1.lowercased()
            if count(w+"s")==0,count(w)>0 {out.replaceSubrange(m.range,with:String(m.output.1))}
        }
        return out
    }
    /// "Which university did the founder of Nvidia go to" was answered from memory, wrongly. The page of Nvidia names the founder, and then it is a question about a person.
    func bridged(_ q:String)->String? {
        let job=#"(?i)\bthe (founder|co-founder|creator|director|author|writer|ceo|inventor|composer|lead singer|developer|architect) of (?:the (?:movie|film|book|game|show|company|novel) )?"#
        guard let r=q.range(of:job,options:.regularExpression) else{return nil}
        let kind=String(q[r]).lowercased(),rest=String(q[r.upperBound...])
        guard let end=rest.range(of:#"(?i)(?: (?:go|goes|went|attend|attended|study|studied|born|die|died|live|lives|from|marry|married|grow|grew|make|made|direct|write|win|won|start|started|get|got|work|worked|have)\b.*)?\W*$"#,options:.regularExpression) else{return nil}
        let name=String(rest[..<end.lowerBound]),tail=String(rest[end])
        // "Who is the founder of Nvidia" is one step.
        guard !name.isEmpty,name.split(separator:" ").count<7,tail.contains(where:\.isLetter) || Self.has(q,#"\b(?:where|when) (?:is|was)\b|\bhow old\b"#) else{return nil}
        let key=kind.contains("founder") ? "founders?":kind.contains("director") ? "director":kind.contains("author") || kind.contains("writer") ? "(?:author|writer)s?":kind.contains("ceo") ? "key people":"(?:creators?|inventors?|composers?|developers?|architects?|designers?)"
        var ids=[Int64](),keys=[Self.words(name)];if keys[0].first=="the" {keys.append(Array(keys[0].dropFirst()))}
        for k in keys where !k.isEmpty {rows("select id from name join page on id=page where name=? and links>50 order by links desc limit 8",[k.joined(separator:" ")]){ids.append(sqlite3_column_int64($0,0))}}
        for id in ids {
            for line in (read(id).first{$0.kind == .fact}?.body ?? "").components(separatedBy:" | ") where Self.has(line,"^"+key+": ") {
                let list=line.components(separatedBy:": ").dropFirst().joined(separator:": ").components(separatedBy:";").map{$0.trimmingCharacters(in:.whitespaces)}
                let who=(kind.contains("ceo") ? list.first{$0.contains("CEO")}:list.first)?.replacingOccurrences(of:#" *\(.*$"#,with:"",options:.regularExpression) ?? ""
                if (2...4).contains(who.split(separator:" ").count),who.first?.isUppercase==true {return q.replacingCharacters(in:r.lowerBound..<q.endIndex,with:who+tail)}
            }
        }
        return nil
    }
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

    /// How well known the least known thing in a question is, by how many pages link to it. What the model learned well is what many people wrote about.
    func fame(_ question:String)->Double {
        let list=Self.words(question);var low=Double.infinity,k=0
        while k<list.count {
            var took=1
            for n in stride(from:min(5,list.count-k),through:1,by:-1) {
                let part=Array(list[k..<k+n])
                if Self.filler.contains(part[0]) || Self.filler.contains(part[n-1]) || n==1 && (Self.common.contains(part[0]) || Self.plainWords.contains(part[0]) || Self.asked.contains(part[0]) || count(part[0])>=20000 || Int(part[0]) != nil) {continue}
                var most = -1.0
                rows("select max(links) from name join page on id=page where name=?",[part.joined(separator:" ")]){if sqlite3_column_type($0,0) != SQLITE_NULL {most=sqlite3_column_double($0,0)}}
                if most<0,n>1 {continue}
                // "Hosted" has no page and is no name. "Rucklidge" is one hardly anyone wrote about.
                if n==1,most<0 {if count(part[0])>=400 {continue};most=0}
                low=min(low,most)
                took=n;break
            }
            k+=took
        }
        return low
    }
    func familiar(_ question:String)->Bool {Self.words(question).count<12 && fame(question)>=150}
    /// "Amal Kumar Sarkar was never the Chief Justice of India." He was. Saying a question is wrong needs as much proof as answering it.
    nonisolated static func denies(_ question:String,_ answer:String)->Bool {
        if has(answer,#"^\W*there (?:is|are|was|were|has been|have been) no\b"#),!has(question,#"^\W*(?:is|are|was|were|did|does|do|has|have|had|can)\b"#) {return true}
        // "Which sea is so salty people float in it" was told that no sea is.
        if has(question,#"^\W*(?:which|what|who)\b"#),!has(question,#"\b(?:not|never|no|any)\b|n['’]t\b"#),has(answer,#"^\W*no (?:\w+ ){1,3}(?:is|are|was|were|has|have|can|did|does)\b"#) {return true}
        return !has(question,#"^\W*(?:(?:so|but|and|ok|yo|hey|wait)\W+)*(?:is|are|was|were|did|does|do|has|have|had|can|could|will|would|should|why)\b"#) && !has(question,#"\b(?:not|never|no)\b|n['’]t\b"#)
            && has(pieces(answer).first ?? "",#"\b(?:never|(?:was|were|is|are|did|does|do|has|have) not|no (?:such|mention|record|official|known))\b|n['’]t\b"#)
    }
    /// Whether an answer from memory may stand: a short question about well-known things, or one with a witness.
    func standing(_ question:String,_ answer:String)->Bool {
        // Asked twice, it said Daniel Alves kept goal for Brazil both times. A name or a record needs a line that says so.
        // From memory, Albert Pujols hit 543 home runs. It was 703.
        // "Which company made India's first chip" and "which school did he go to" ask for a name as much as "who" does.
        witnessed(question,answer) || !Self.asksName(question) && !Self.has(question,#"\b(?:which|what) (?:\w+ ){0,2}(?:company|school|university|college|city|town|village|team|club|actor|actress|singer|player|president|person|hospital|newspaper|label|studio)\b"#) && Self.extreme(question)==nil && (Self.explains(question) || familiar(question)) && (!Self.has(question,#"\bhow many\b"#) || ordinary(question))
    }
    /// An answer from memory needs a witness: one line, on a page named in the question or the answer, that has both the answer and what was asked. Asked four times, it said "John Glenn" four times about a man who never met him.
    func witnessed(_ question:String,_ answer:String)->Bool {
        let first=Self.pieces(answer).first ?? answer,asked=Set(Self.evidence(question))
        let new=Set(Self.unsupported("x "+first,asked).flatMap(Self.evidence)).subtracting(asked)
        let asks=Self.telling(question).map{w in (([w]+(Self.similar[w] ?? [])).map{String($0.prefix(max(4,$0.count-2)))},max(1,18-log2(Double(1+count(w)))))}
        guard !new.isEmpty,!asks.isEmpty else{return false}
        let whole=asks.reduce(0){$0+$1.1}
        var ids=[Int64]()
        for text in [first,question] {
            for m in text.matches(of:#/\p{Lu}[\p{L}\d'’.-]*(?: (?:of |the |de |da |van |von |al |and )?[\p{Lu}\d][\p{L}\d'’.-]*)*/#) {
                let name=Self.words(String(m.output).replacingOccurrences(of:#"['’]s\b"#,with:"",options:.regularExpression)).joined(separator:" ")
                if name.count>3 {rows("select page from name where name=? limit 3",[name]){let id=sqlite3_column_int64($0,0);if !ids.contains(id) {ids.append(id)}}}
            }
        }
        for n in find(question).notes.prefix(1) {if let id=id(of:String(n.source.dropFirst(Self.source.count))),!ids.contains(id) {ids.append(id)}}
        for id in ids.prefix(8) {
            for part in read(id) {
                for l in part.kind == .fact ? part.body.components(separatedBy:" | "):Self.sentences(part.body) {
                    let own=Self.evidence(part.title+" "+l),here=Set(own)
                    guard new.filter({here.contains($0)}).count*5>=new.count*4 else{continue}
                    if asks.reduce(0,{sum,w in sum+(own.contains{o in w.0.contains{o.hasPrefix($0)}} ? w.1:0)})>=whole*0.6 {return true}
                }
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
        guard db != nil else{return nil}
        // "The 1987 Kelmont Prize for physics" matched 1987 and physics, and it named three real physicists.
        if let w=Self.words(question).first(where:{$0.count>4 && $0.allSatisfy(\.isLetter) && count($0)==0 && !(found.fixes[$0].map{fix in count(fix)>=2000 || found.notes.contains{Self.has($0.source+" "+$0.text,NSRegularExpression.escapedPattern(for:fix))}} ?? found.notes.isEmpty) && !Self.filler.contains($0) && !Self.asked.contains($0)}) {return w}
        guard found.notes.isEmpty || Self.partial(question,found) else{return nil}
        // A title or term whose words never meet on any page, such as "thornwick syndrome". It gave a fake painting to David Hockney every time it was asked.
        let term=#"(?i)^\W*(?:who (?:wrote|painted|directed|invented|founded|composed|sang|sings|discovered|created|made|designed|coached|started)|(?:what|whats|what's|what’s)(?: is| was| are| were)?) ((?:the |a |an )?(?:[\p{L}'’-]+ ?){2,6})(?: (?:in|of) \d{3,4})?$"#
        let bare=question.replacingOccurrences(of:#"[?!.,]+\s*$"#,with:"",options:.regularExpression)
        if bare.range(of:term,options:.regularExpression) != nil {
            let part=bare.replacingOccurrences(of:term,with:"$1",options:.regularExpression).trimmingCharacters(in:.whitespaces),list=Self.telling(part)
            if (2...4).contains(list.count),!Self.has(part,#"\b(?:my|your|ur|our|you|me|i|this|that|these|those|it|he|she|they|does|do|did|is|are|if|when|to|most|goes|go|runs|flows|borders|through|thru|last|new|first|next|used|\p{L}{3,}est)\b"#) {
                var met=false
                rows("select rowid from find where find match ? limit 1",[list.map{"\""+$0+"\""}.joined(separator:" AND ")]){_ in met=true}
                let near=found.notes.first.map{Self.words(String($0.source.dropFirst(Self.source.count))).joined(separator:" ")} ?? ""
                if !met,near.isEmpty || Self.distance(Array(list.joined(separator:" ").utf8),Array(near.utf8),limit:2)>2 {return part.replacingOccurrences(of:"(?i)^(?:the|a|an) ",with:"",options:.regularExpression)}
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
    /// "Flumoxin" is made up and one letter from Flemoxin. From memory, it became a brand of antibiotic.
    func misspelt(_ found:Found)->(name:String,page:String)? {
        found.fixes.first{count($0.key)<3 && count($0.value)<1500}.map{($0.key,$0.value)}
    }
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
        // "How I met your mother s6 ep 13" is all everyday words, and its answer is not.
        q.range(of:#"\S \p{Lu}\p{Ll}|\d"#,options:.regularExpression)==nil && Self.telling(q).allSatisfy{count($0)>=700 || count(String($0.dropLast()))>=700}
    }
    /// Every sentence in the encyclopedia that claims a record is in one small table. Only a plain claim about exactly what was asked counts:
    /// "the world's largest lake", not "the largest lake in Ontario" or "the largest freshwater lake".
    func records(_ question:String)->[(title:String,line:String)] {
        guard Self.extreme(question) != nil,!Self.has(question,#"\b(?:newest|latest)\b"#),
              let m=question.range(of:#"(?i)\b(?:most|\w{2,}est)\b"#,options:.regularExpression) else{return []}
        let most=question[m].lowercased(),kin=["largest":["biggest"],"biggest":["largest"],"tallest":["highest"],"highest":["tallest"],"richest":["wealthiest"],"wealthiest":["richest"]][most] ?? []
        let wide=Set(["world","earth","history","ever","time","all","planet","country","countries","person","people","human"])
        let asked=Self.telling(question).filter{$0 != most && !wide.contains($0)}
        guard let noun=Self.words(String(question[m.upperBound...])).first(where:{w in asked.contains(w)}) else{return []}
        func forms(_ w:String)->[String] {([w]+(Self.similar[w] ?? [])+(w=="oscars" || w=="oscar" ? ["academy award"]:w=="rings" ? ["championship","title"]:[])).map{$0.count>4 && $0.hasSuffix("s") ? String($0.dropLast()):$0}}
        func any(_ w:String)->String {forms(w).map{NSRegularExpression.escapedPattern(for:$0)+"(?:e?s)?\\b"}.joined(separator:"|")}
        let near="\\b(?:"+([most]+kin).joined(separator:"|")+") ((?:[\\w'’-]+ ){0,2}?)(?:"+any(noun)+")"
        func term(_ w:String)->String {"("+forms(w).map{"("+$0.split(separator:" ").map{"\""+$0+"\"*"}.joined(separator:" AND ")+")"}.joined(separator:" OR ")+")"}
        let match="("+([most]+kin).joined(separator:" OR ")+") AND "+term(noun)
        let scoped=asked.count>1,past=Self.has(question,#"\b(?:was|were|did|ever)\b"#),own=Set(Self.words(question))
        var out=[(Double,String,String)]()
        rows("select p.title,p.links,t.body from topfind f join top t on t.id=f.rowid join page p on p.id=t.page where topfind match ? limit 6000",[match]){r in
            let title=Self.text(r,0),links=sqlite3_column_double(r,1),line=Self.text(r,2)
            guard let hit=line.range(of:near,options:[.regularExpression,.caseInsensitive]) else{return}
            let whole=(title+" "+line).lowercased()
            guard asked.allSatisfy({w in whole.range(of:"\\b(?:"+any(w)+")",options:.regularExpression) != nil}) else{return}
            // Words between "largest" and "lake" narrow the claim, unless they were asked for.
            let between=Self.words(String(line[hit])).dropFirst().dropLast().filter{!own.contains($0) && !["ever","all","time"].contains($0)}
            if between.contains(where:{w in !forms(noun).contains{w.hasPrefix($0)}}) {return}
            // "Most Super" goes on with "Bowl wins".
            var end=hit.upperBound
            while let next=line[end...].range(of:#"^ [\w'’]+"#,options:.regularExpression),case let w=line[next].dropFirst().lowercased(),w=="awards" || asked.contains(where:{forms($0).contains{w.hasPrefix($0)}}) {end=next.upperBound}
            let after=String(line[end...].prefix(60)),before=String(line[..<hit.lowerBound].suffix(50))
            let world=#"(?i)\b(?:world|earth|history|all[- ]time|ever|any (?:player|person|individual|country)|planet|solar system)\b"#
            if let place=after.range(of:#"(?i)^[ ,]*(?:(?:won|scored|held|known|recorded) )?(?:in|on|at|by|for|of|entirely|situated|located|to|from|with) (?!(?:the |all |its |his |her )?(?:world|earth|history|time|planet|area|volume|population|size|far|any)\b)[^,.;]+"#,options:.regularExpression),!Self.words(String(after[place])).contains(where:{asked.contains($0)}),after[place].range(of:#"^[^\d]*\(?\d+\)?"#,options:.regularExpression)==nil || Self.has(String(after[place]),#"\b(?:a|an) (?!individual|person|player)\w+"#) {return}
            // "By a catcher", "in one quarter", "in a Game 7": a smaller record than the one asked about.
            if Self.has(after,#"^[^.;]{0,40}?\b(?:by an? |in (?:a|an|one|any|her|his|its) (?!row\b)|(?:in|of) (?:present|modern)[- ])"#),!Self.has(after,#"^[^.;]{0,30}?\bby an? (?:player|person|individual)\b"#) {return}
            // On the page about Guam, it is Mount Lamlam that is the tallest. The claim has to be about the page itself.
            let head=String(line[..<hit.lowerBound]).replacingOccurrences(of:#"^[^:.]{2,60}: "#,with:"",options:.regularExpression)
            guard Self.has(head,#"\b(?:it|he|she|they)\b"#) || !Set(Self.words(head)).isDisjoint(with:Self.words(title.replacingOccurrences(of:#" \(.*"#,with:"",options:.regularExpression)).filter{$0.count>3 && !forms(noun).contains($0)}) else{return}
            if Self.has(after,#"^ (?:nominat|allowed|lost)|^[^.;]{0,30}\b(?:in|from|since|until|between) \(?(?:1\d|20)\d\d|\b(?:after|at the time|county)\b"#) || Self.has(head,#"\b(?:if|claim(?:s|ed)?|became|length,|over \d+ years|(?:from|between|in) (?:1\d|20)\d\d)\b"#) {return}
            if head.count>110 || !Self.has(after,#"^(?:\W|$)*(?:$|[.;,(–—]| ?(?:and|or|in|on|of|by|with|won|win|wins|titles?|ever|scored|at|to|that|which|known|year-round|has|have|held)\b)"#) || Self.has(after,#"^,? (?:in|of),? and\b"#) {return}
            if !Self.has(most,"most"),!noun.hasSuffix("s"),line[hit].lowercased().hasSuffix("s") {return}
            // "Six of the world's ten highest mountains" names none.
            if Self.has(before,#"\b(?:two|three|four|five|six|seven|eight|nine|ten|\d+) $"#) || links<100 {return}
            if Self.has(before,#"\b(?:former|previous|once|formerly|then|if|nearly|almost)\b"#) {return}
            if !past,Self.has(before,#"\b(?:was|were|had)\b"#) {return}
            if !scoped,(before+line[hit]+after).range(of:world,options:.regularExpression)==nil {return}
            out.append((log10(links+1)+(Self.has(before,#"\b(?:world|earth)['’]s |record for (?:the )?$"#) ? 1:0)+(Self.words(title).contains{Set(forms(noun)).contains($0)} ? -0.5:0),title,line))
        }
        return out.sorted{$0.0>$1.0}.reduce(into:[(title:String,line:String)]()){o,x in if o.isEmpty {o.append((x.1,x.2))}}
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
    // "Good News Club v. Milford" was cut in half at the "v.".
    private static let short=["v.","vs.","St.","Dr.","Mr.","Mrs.","Ms.","Jr.","Sr.","Inc.","Mt.","No.","Gen.","Sen.","Gov."].map{Array($0.utf8)}
    private static func sentences(_ body:String)->[String] {
        var out=[String](),now=[UInt8]()
        let b=Array(body.utf8)
        for (i,c) in b.enumerated() {
            let end=c==32 && i>1 && i+1<b.count && [33,46,63].contains(b[i-1]) && (65...90).contains(b[i+1]) && !(65...90).contains(b[i-2]) && !(b[i-1]==46 && short.contains(where:{now.count>$0.count && now.suffix($0.count).elementsEqual($0) && !(97...122).contains(now[now.count-$0.count-1] | 32)}))
            if c==10 || end {out.append(String(decoding:now,as:UTF8.self));now=[]} else {now.append(c)}
        }
        // The packing cut a few lines mid-name: "attended parochial school at St."
        return (out+[String(decoding:now,as:UTF8.self)]).filter{l in l.utf8.count>15 && ![" St."," Dr."," Mr."," Mrs."].contains(where:l.hasSuffix)}
    }
    private enum Kind {case lead,fact,more}
    private struct Part {let title:String,kind:Kind,body:String,links:Double;var lead:Bool {kind == .lead}}
    private var opened=[Int64:[Substring]]()
    /// Pages are packed together in compressed blocks, so one lookup opens a few of them.
    private func read(_ id:Int64)->[Part] {
        var title="",links=0.0,block=Int64(0),at=0
        rows("select title,links,block,at from page where id=\(id)",[]){title=Self.text($0,0);links=sqlite3_column_double($0,1);block=sqlite3_column_int64($0,2);at=Int(sqlite3_column_int64($0,3))}
        if title.isEmpty {return []}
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
        // Some leads lost the dash: "(May 29, 1917November 22, 1963)", and nobody could work out his age.
        let lead=text[0].replacingOccurrences(of:#"\b((?:\d{1,2} )?(?:January|February|March|April|May|June|July|August|September|October|November|December)(?: \d{1,2},)? \d{4})(?=(?:\d{1,2} )?(?:January|February|March|April|May|June|July|August|September|October|November|December)\b)"#,with:"$1 – ",options:.regularExpression)
        var parts=[Part(title:title,kind:.lead,body:lead,links:links)]
        // The box keeps a note apart from its name: "Nectanebo II; (last native); Cleopatra". The note belongs to the name before it.
        if !text[1].isEmpty {parts.append(Part(title:title,kind:.fact,body:text[1].replacingOccurrences(of:"; (",with:" ("),links:links))}
        for line in text[2].split(separator:"\n") {parts.append(Part(title:title,kind:.more,body:String(line),links:links))}
        return parts
    }

    /// `topic` is the page the last answer used and `before` the question it answered, for follow-ups such as "where did he go to school".
    /// "What is the longest river" means of all. The Loire is only the longest in France, so a line counts only if it speaks of the whole world.
    nonisolated static func record(_ question:String,_ found:Found)->Found {
        guard let r=question.range(of:#"(?i)^\W*(?:(?:so|ok|okay|and|yo|bro|hey|also|then)\W+)*(?:what|which|who)(?:['’]?s| is| are| was)? the (?:\w+est|most \w+) \w+(?: \w+)?(?: (?:in the world|on earth|ever|of all time))?\W*$"#,options:.regularExpression),
              let most=question[r].range(of:#"(?i)\b(?:\w+est|most \w+)\b"#,options:.regularExpression) else{return found}
        let asked=question[most].lowercased(),word=["biggest","largest"].contains(asked) ? "(?:biggest|largest)":["tallest","highest"].contains(asked) ? "(?:tallest|highest)":NSRegularExpression.escapedPattern(for:asked)
        let rest=String(question[most.upperBound...]).replacingOccurrences(of:#"(?i) (?:in the world|on earth|ever|of all time)\W*$"#,with:"",options:.regularExpression)
        guard !has(rest,#"\b(?:in|on|of)\b"#),let noun=words(rest).last else{return found}
        let stem=NSRegularExpression.escapedPattern(for:String(noun.prefix(max(4,noun.count-2))))
        let whole=#"(?:in the world|on earth|of earth|world['’]s|of all|ever|in the solar system|in the universe)"#
        func says(_ t:String)->Bool {
            has(t,#"(?<!-)(?<!second )(?<!third )(?<!fourth )(?<!fifth )\b"#+word+#"\b "#+stem+#"\w*(?:(?! in | of (?!all|earth))[^.,;])*? ?\b"#+whole) || has(t,#"world['’]s "#+word+#" "#+stem)
        }
        let pages=Set(found.notes.filter{says($0.text)}.map(\.source))
        var out=found;out.notes=found.notes.filter{pages.contains($0.source)}
        return out.notes.isEmpty ? Found():out
    }
    /// A question that sets two things side by side: "Is Canada bigger than China", "Could Mozart have met Napoleon".
    nonisolated static func weighs(_ q:String)->Bool {
        has(q,#"\bhow old (?:was|were) .+ when\b|\b(?:by )?how much (?:\w+er|more)?\b.*\bthan\b"#) ||
        has(q,#"^\W*(?:(?:so|ok|okay|and|but|wait|yo|bro|hey|also)\W+)*(?:is|are|was|were|did|does|do|could|can|has|have|had|which|who|what)\b"#) &&
        has(q,#"\b(?:\w+er|more|less|worse|better) (?:\w+ ){0,3}than\b|\b(?:both|same|together|alive|teammates?|before|after|during|older|younger|earlier|came first)\b|\b(?:met|meet|play(?:ed)?|work(?:ed)?|dat(?:e|ed)|f(?:ight|ought)|go|went|stud(?:y|ied)|act(?:ed)?|know|knew|related|friends)\b.*\b(?:with|to|and|each|against)\b|\b(?:met|meet|date|know|fight)\b|\b(?:which|who)\b.*\b(?:\w+(?:er|est)|more|less|most|fewer)\b.* or "#)
    }
    /// What to ask about each side on its own.
    private static func each(_ q:String,_ name:String)->String {
        for (p,ask) in [("bigger|larger|smaller|biggest|largest|size","how big is "),("hotter|colder|warmer|cooler|hot|cold","what is the temperature of "),("taller|higher|shorter|tall","how tall is "),("longer|long","how long is "),("heavier|lighter","how heavy is "),("denser|dense","what is the density of "),("faster|slower|fast","how fast is "),("deeper|deep","how deep is "),("richer|rich|wealthier","what is the net worth of "),("populated|populous|people","what is the population of ")] where has(q,#"\b(?:"#+p+#")\b"#) {return ask+name}
        return has(q,#"\b(?:college|school|university|study|studied|graduate|finish)\b"#) ? "where did "+name+" go to college":"when was "+name
    }
    /// Reads up on each side from its own page. Searched as one line, "Is Venus hotter than Mercury" opened Dua Lipa.
    func sides(_ question:String)->Found? {
        guard Self.weighs(question) else{return nil}
        let list=Self.words(question),flat=question.folding(options:.diacriticInsensitive,locale:nil)
        // In "is gold denser than lead", what stands on each side is a thing, however plain the word.
        var plain=Set<String>()
        if let m=question.range(of:#"(?i)^\W*(?:is|are|was|were) (?:the |an? )?[\w'’ -]+? (?:\w+er|more \w+|less \w+) than (?:the |an? )?[\w'’ -]+"#,options:.regularExpression) {
            let halves=Self.words(String(question[m]).replacingOccurrences(of:#"(?i)^\W*(?:is|are|was|were) (?:the |an? )?"#,with:"",options:.regularExpression)),cut=halves.firstIndex(of:"than") ?? 0
            if cut>1 {plain=[halves[..<(cut-1)].last!,halves.last!]}
        }
        var used=Set<Int>(),two=[(at:Int,name:String,id:Int64,title:String)]()
        for n in stride(from:min(5,list.count),to:0,by:-1) {
            for i in 0...(list.count-n) where used.isDisjoint(with:i..<i+n) {
                let run=Array(list[i..<i+n]),name=run.joined(separator:" ")
                guard n>1 || plain.contains(name) || !(Self.filler.contains(name) || Self.asked.contains(name) || Self.plainWords.contains(name) || Self.common.contains(name)),!Self.filler.contains(run[0]),!Self.filler.contains(run[n-1]) || run[n-1].count<3 else{continue}
                let typed=flat.range(of:"(?i)(?<=\\w )"+NSRegularExpression.escapedPattern(for:name)+"\\b",options:.regularExpression).map{flat[$0].first?.isUppercase==true} ?? false
                var best:(id:Int64,title:String,links:Double)?
                // A shoe called LeBron James made Nike the best-known page of that name.
                rows("select id,title,links from name join page on id=page where name=? order by links desc limit 6",[name]){let one=(sqlite3_column_int64($0,0),Self.text($0,1),sqlite3_column_double($0,2))
                    if best==nil || Self.words(one.1)==run && Self.words(best!.title) != run && one.2>best!.links*0.1 {best=one}}
                if n==1,typed,best.map({$0.links<900}) ?? true {rows("select id,title,links from name join page on id=page where name>? and name<? order by links desc limit 1",[name+" ",name+"!"]){if sqlite3_column_double($0,2)>(best?.links ?? 0)*3 {best=(sqlite3_column_int64($0,0),Self.text($0,1),sqlite3_column_double($0,2))}}}
                // A plain lower-case word has to be a well-known page of its own.
                // "DNA and RNA" is two things; "Trinidad and Tobago" is one.
                if let best,run.contains("and"),!Self.words(best.title).contains("and") {continue}
                if run.contains("together") {continue}
                guard let best,typed || n>1 || plain.contains(name) || best.links>1500 && (Self.words(best.title).filter{!Self.filler.contains($0)}==[name] || name.count>3 && Self.words(best.title).contains(name) && read(best.id).contains{$0.kind == .fact && $0.body.contains("birth date")} || name.count>2 && String(Self.words(best.title).compactMap(\.first)).hasPrefix(name)),!two.contains(where:{$0.id==best.id}) else{continue}
                used.formUnion(i..<i+n);two.append((i,name,best.id,best.title))
            }
        }
        guard two.count>1 else{return nil}
        two.sort{$0.at<$1.at};two=Array(two.prefix(2))
        // Beside Venus, "Mercury" is the planet and not the record label: take the two pages of the same kind, whose fact boxes list the same things.
        func others(_ k:Int)->[(id:Int64,title:String,keys:Set<String>,exact:Double)] {
            var pages=[(id:Int64,title:String)]()
            var most=0.0
            // A far less known namesake is not meant: Nile the band, Napoleon the actor.
            if !two[k].name.contains(" ") {rows("select id,title,links from name join page on id=page where name=? order by links desc limit 6",[two[k].name]){let n=sqlite3_column_double($0,2);most=max(most,n);if n>most*0.1 {pages.append((sqlite3_column_int64($0,0),Self.text($0,1)))}}}
            if !two[k].name.contains(" "),two[k].name.count>2,most<900 {rows("select id,title from name join page on id=page where name>? and name<? order by links desc limit 6",[two[k].name+" ",two[k].name+"!"]){let id=sqlite3_column_int64($0,0);if !pages.contains(where:{$0.id==id}) {pages.append((id,Self.text($0,1)))}}}
            if !pages.contains(where:{$0.id==two[k].id}) {pages.insert((two[k].id,two[k].title),at:0)}
            return pages.map{p in
                let box=read(p.id).first{$0.kind == .fact}?.body ?? ""
                return (p.id,p.title,Set(box.components(separatedBy:" | ").compactMap{part in part.range(of:": ").map{String(part[..<$0.lowerBound])}}),Self.words(p.title.components(separatedBy:" (")[0]).joined(separator:" ")==two[k].name ? 1.5:Self.words(p.title).joined(separator:" ").hasPrefix(two[k].name+" ") ? 1.2:0)
            }
        }
        let a=others(0),b=others(1)
        if a.count>1 || b.count>1 {
            var top = -Double.infinity
            for (x,l) in a.enumerated() {for (y,r) in b.enumerated() where l.id != r.id {
                let alike=Double(l.keys.intersection(r.keys).count)/Double(max(4,min(l.keys.count,r.keys.count)))
                let score=alike*2+l.exact+r.exact-Double(x+y)*0.1
                if score>top {top=score;two[0].id=l.id;two[0].title=l.title;two[1].id=r.id;two[1].title=r.title}
            }}
        }
        var out=Found()
        for (k,side) in two.enumerated() {
            let page=read(side.id),other=Self.words(two[1-k].title).filter{$0.count>3 && !Self.filler.contains($0)}.last ?? two[1-k].name
            var texts=[String]()
            if let lead=page.first(where:{$0.lead}).flatMap({Self.sentences($0.body).first}) {texts.append(lead)}
            if let box=page.first(where:{$0.kind == .fact})?.body {
                // What is being compared comes first: the area of Russia is far down its box.
                let parts=box.components(separatedBy:" | "),keys=[("bigger|larger|smaller|size","area|population|length|mass|radius|height|size|weight"),("hotter|colder|warmer|cooler","temp"),("taller|higher|shorter","height|elevation|roof"),("longer","length"),("heavier|lighter","mass|weight|density"),("denser","density"),("faster|slower","speed"),("deeper","depth"),("first|older|younger|before|after|earlier","birth date|established|founded|invent|introduc|released|opened|built|completed|start|date|year")].first{Self.has(question,#"\b(?:"#+$0.0+#")\b"#)}?.1
                let asked=keys.map{k in parts.filter{Self.has($0,"^[^:]*(?:"+k+")[^:]*:")}} ?? []
                texts.append("Details: "+(asked.prefix(8)+parts.prefix(9).filter{!asked.contains($0)}).joined(separator:" | ").prefix(520))
            }
            // "Richer" and "more people" are said in sentences, and the newest one counts: Bezos was richest in 2018.
            if let about=[("richer|poorer|wealthier|money","net worth|wealthiest|richest"),("people|populated|populous|population","populous|population (?:of|grew|is|was|exceed\\w*)")].first(where:{Self.has(question,#"\b(?:"#+$0.0+#")\b"#)})?.1 {
                func newest(_ l:String)->Int {Self.words(l).compactMap{$0.count==4 ? Int($0):nil}.filter{$0>1900 && $0<2100}.max() ?? 0}
                let told=page.filter{$0.kind != .fact}.flatMap{Self.sentences($0.body)}.filter{Self.has($0,#"\b(?:"#+about+#")\b"#) && $0.count<400}
                for l in told.prefix(1)+told.sorted(by:{newest($0)>newest($1)}).prefix(1) where !texts.contains(l) {texts.append(l)}
            }
            for n in find(Self.each(question,side.title),limit:900).notes where n.source==Self.source+side.title && !texts.contains(where:{$0.hasPrefix(n.text.prefix(40))}) && texts.count<5 {texts.append(n.text)}
            // Lines on this page that name the other one often settle it.
            for line in page.filter({$0.kind != .fact}).flatMap({Self.sentences($0.body)}) where Self.words(line).contains(other) && !texts.contains(line) && line.count<400 {texts.append(line);if texts.count>6 {break}}
            for t in texts {out.notes.append(Passage(source:Self.source+side.title,text:t));out.evidence.formUnion(Self.evidence(t))}
        }
        return out
    }
    /// "How old are Beyonce and Rihanna" read up on Rihanna alone. Everyone named gets the start of their page.
    func everyone(_ question:String,_ found:Found)->Found {
        guard !found.notes.isEmpty,Self.has(question,#"\b(?:and|with|as|or|than|vs)\b"#) else{return found}
        let list=Self.words(question),flat=question.folding(options:.diacriticInsensitive,locale:nil);var found=found,used=Set<Int>(),people=[(name:String,page:String)]()
        for n in stride(from:min(4,list.count),to:0,by:-1) {
            for i in 0...(list.count-n) where used.isDisjoint(with:i..<i+n) {
                let run=list[i..<i+n],name=run.joined(separator:" ")
                guard !run.contains(where:{Self.filler.contains($0) || Self.asked.contains($0) || Self.plainWords.contains($0)}) else{continue}
                // One word is only a person when it was typed as a name: "Tua".
                if n==1,flat.range(of:"(?i)(?<=\\w )"+NSRegularExpression.escapedPattern(for:name)+"\\b",options:.regularExpression).map({flat[$0].first?.isUppercase==true}) != true {continue}
                var pages=[(id:Int64,title:String)]()
                rows("select id,title from name join page on id=page where name=? order by links desc limit 6",[name]){pages.append((sqlite3_column_int64($0,0),Self.text($0,1)))}
                if n==1 {rows("select id,title from name join page on id=page where name>? and name<? order by links desc limit 8",[name+" ",name+"!"]){pages.append((sqlite3_column_int64($0,0),Self.text($0,1)))}}
                // "Tua" is a town first; the one with a birthday is meant.
                guard let page=pages.first(where:{p in read(p.id).contains{$0.body.contains("birth date:") || Self.has($0.body,#"\(born |\(\w+ \d{1,2}, \d{4} ?[–-]"#)}}) else{continue}
                used.formUnion(i..<i+n);people.append((name,page.title))
            }
        }
        guard people.count>1 else{return found}
        for person in people where !found.notes.contains(where:{$0.source==Self.source+person.page}) {
            // The same thing is asked of each: "How old are Beyonce".
            let start=read(id(of:person.page) ?? 0),lead=start.first{$0.lead}.map{Self.sentences($0.body).first ?? ""} ?? "",box=start.first{$0.kind == .fact}?.body ?? ""
            for text in [lead,box.isEmpty ? "":"Details: "+String(box.prefix(320))] where !text.isEmpty {found.notes.insert(Passage(source:Self.source+person.page,text:text),at:min(2,found.notes.count));found.evidence.formUnion(Self.evidence(text))}
        }
        return found
    }
    private func id(of title:String)->Int64? {
        var id:Int64?
        rows("select id from name join page on id=page where name=? and title=? limit 1",[Self.words(title).joined(separator:" "),title]){id=sqlite3_column_int64($0,0)}
        return id
    }
    /// It read "19 March 2017" and wrote "December 19, 2017". A day and year on the page keep the page's month.
    nonisolated static func dated(_ text:String,_ notes:[String])->String {
        let month="(January|February|March|April|May|June|July|August|September|October|November|December)",all=notes.joined(separator:" ")
        guard let us=try? NSRegularExpression(pattern:month+#" (\d{1,2}), (\d{4})"#),let uk=try? NSRegularExpression(pattern:#"(\d{1,2}) "#+month+#" (\d{4})"#) else{return text}
        var known=[String:Set<String>]()
        func each(_ r:NSRegularExpression,_ s:String,_ m:Int,_ d:Int,_ use:(String,String,NSRange)->Void) {for x in r.matches(in:s,range:NSRange(s.startIndex...,in:s)) {func g(_ i:Int)->String {String(s[Range(x.range(at:i),in:s)!])};use(g(m),g(d)+" "+g(3),x.range(at:m))}}
        each(us,all,1,2){m,k,_ in known[k,default:[]].insert(m)};each(uk,all,2,1){m,k,_ in known[k,default:[]].insert(m)}
        var swaps=[(NSRange,String)]()
        for (r,m,d) in [(us,1,2),(uk,2,1)] {each(r,text,m,d){month,k,at in if let real=known[k],real.count==1,!real.contains(month) {swaps.append((at,real.first!))}}}
        var out=text as NSString
        for (at,m) in swaps.sorted(by:{$0.0.location>$1.0.location}) {out=out.replacingCharacters(in:at,with:m) as NSString}
        return out as String
    }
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
        // Asked for the leader of Ghana, it named the last one from memory. The page on the office has today's.
        let led=question.replacingOccurrences(of:#"(?i)\b([\p{L}. ]+?)['’]s? (?:current )?leader\b"#,with:"leader of $1",options:.regularExpression).replacingOccurrences(of:#"(?i)leader of (?:who|whos) (?:is|was) "#,with:"leader of ",options:.regularExpression)
        if let m=led.range(of:#"(?i)\b(?:leader|head of state|head of government|ruler) of (?:the )?[\p{L} .'’-]+?(?=\W*$| (?:now|right now|rn|today|currently|these days)\b)"#,options:.regularExpression) {
            let place=led[m].replacingOccurrences(of:#"(?i)^.*? of (?:the )?"#,with:"",options:.regularExpression)
            var one=Found(),seen=Set<String>()
            for office in ["president of ","prime minister of ","chancellor of ","supreme leader of ","king of "] {
                for the in ["","the "] {
                    var title=""
                    rows("select title from name join page on id=page where name=? order by page limit 1",[Self.words(office+the+place).joined(separator:" ")]){title=Self.text($0,0)}
                    guard Self.has(title,#"^(?:president|prime minister|chancellor|supreme leader|king|monarchy) of "#),seen.insert(title).inserted else{continue}
                    let two=find("who is the "+title,limit:limit/2)
                    one.notes+=two.notes.prefix(4);one.evidence.formUnion(two.evidence)
                }
            }
            if !one.notes.isEmpty {return one}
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
                    // "A matrix" is not a misspelled "S matrix".
                    if new.count==run.count,zip(run,new).contains(where:{$0 != $1 && $0.count<3}) {continue}
                    for (k,w) in run.enumerated() where !new.contains(w) {found.fixes[w]=new.count==run.count ? new[k]:best.name}
                    return with(new)
                }
            }
            return nil
        }
        func corrected(_ list:[String])->[String] {
            // "Messis wife" is Messi's, not a typo for messrs.
            var list=list
            for (i,w) in list.enumerated() where w.count>4 && w.hasSuffix("s") && !w.hasSuffix("ss") {
                let one=String(w.dropLast()),known=count(w)
                if known<60,count(one)>max(known*5,200),!isName([w][...]) {found.fixes[w]=one;list[i]=one}
            }
            list=whole(list) ?? list
            var settled=Set<Int>(),alone=Set<Int>()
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
        let rulings=Self.has(question,#"\b(?:decisions?|cases?|rulings?|opinions?|dissents?)\b"#)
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
                // Asked for a judge's decisions, the lines that name cases matter most.
                if rulings,s.contains(" v. ") {points+=16}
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

extension Wiki {
    /// Best lines for a question over a set of pages, by rare-word overlap.
    func ranked(_ question:String,_ ids:[Int64],_ most:Int)->[(String,String,Double)] {
        let raw=Self.words(question),asked=Array(NSOrderedSet(array:Self.telling(question))) as! [String]
        let joined=Set(zip(raw,raw.dropFirst()).map{$0+$1})
        func stems(_ w:String)->[String] {([w]+(Self.similar[w] ?? [])).map{String($0.prefix(max(4,$0.count-2)))}}
        let want=asked.map{(w:$0,s:stems($0),v:max(1,18-log2(Double(1+count($0)))))}
        let sum=max(1,want.reduce(0){$0+$1.v})
        let date=Self.has(question,#"\b(?:when|what year|what date|what day|which year)\b"#),number=Self.has(question,#"\bhow (?:many|much|old|long|tall|far|big|high)\b"#),person=Self.has(question,#"\bwho(?:'?s|se)?\b"#)
        // Opening pages takes turns, weighing their lines does not.
        let pages=ids.map{read($0)}
        var found=[[(Double,String,String)]](repeating:[],count:pages.count);let lock=NSLock()
        DispatchQueue.concurrentPerform(iterations:pages.count){k in
            let parts=pages[k];guard let title=parts.first?.title else{return}
            var all=[(Double,String,String)]()
            let tw=Self.words(title),glued=tw.filter{joined.contains($0)}
            let inTitle=want.map{w in tw.contains{t in w.s.contains{t.hasPrefix($0)}} || glued.contains{$0.contains(w.w)}}
            let pop=log2(1+(parts.first?.links ?? 0))*0.02*sum/3
            for p in parts {
                let ls=p.kind == .fact ? p.body.components(separatedBy:" | "):Self.sentences(p.body)
                var before=[Bool](repeating:false,count:want.count)
                for (i,l) in ls.enumerated() {
                    let own=Self.words(l),two=Set(own+zip(own,own.dropFirst()).map{$0+$1})
                    let hit=want.map{w in two.contains{t in w.s.contains{t.hasPrefix($0)}}}
                    var s=0.0
                    for j in want.indices {s += want[j].v*(inTitle[j] ? (hit[j] ? 0.9:0.8):hit[j] ? 1:before[j] ? 0.35:0)}
                    s=s/(1+Double(max(0,own.count-25))/120)+pop
                    if p.lead && i==0 {s+=0.06*sum}
                    if date,Self.has(l,#"\b(?:1\d|20)\d\d\b"#) {s+=0.12*sum}
                    if number,Self.has(l,#"\d|\b(?:two|three|four|five|six|seven|eight|nine|ten)\b"#) {s+=0.12*sum}
                    if person,l.range(of:#"[a-z,:] [A-Z][a-z]+ [A-Z][a-z]+"#,options:.regularExpression) != nil {s+=0.08*sum}
                    all.append((s/sum-Double(k)*0.01,title,String(l.prefix(360))))
                    before=hit
                }
            }
            lock.withLock{found[k]=all}
        }
        return found.flatMap{$0}.sorted{$0.0>$1.0}.prefix(most).map{($0.1,$0.2,$0.0)}
    }
    /// Pages whose text holds the rarest words of the question.
    func searched(_ question:String,_ most:Int)->[Int64] {
        let want=(Array(NSOrderedSet(array:Self.telling(question))) as! [String]).map{($0,max(0,18-log2(Double(1+count($0)))))}.filter{count($0.0)>0}.sorted{$0.1>$1.1}
        var out=[Int64](),seen=Set<Int64>()
        func ask(_ ws:[String]) {
            rows("select rowid from find where find match ?\(full != nil && !wide ? " and rowid<=\(Self.famous)":"") order by rowid limit 12",[ws.map{w in "("+([w]+(Self.similar[w] ?? [])).map{"\""+$0+"\""}.joined(separator:" OR ")+")"}.joined(separator:" AND ")]){let i=sqlite3_column_int64($0,0);if seen.insert(i).inserted {out.append(i)}}
        }
        let w=Array(want.prefix(6)).map(\.0)
        guard w.count>1 else{return []}
        ask(w)
        for drop in w.indices.reversed() where w.count>2 && out.count<most {ask(w.enumerated().filter{$0.offset != drop}.map(\.element))}
        if out.count<most/2,w.count>3 {for i in 0..<3 {for j in (i+1)..<min(4,w.count) {ask([w[i],w[j]])}}}
        return Array(out.prefix(most))
    }
    func id2(_ t:String)->Int64? {var id:Int64?;rows("select id from name join page on id=page where name=? and title=? limit 1",[Self.words(t).joined(separator:" "),t]){id=sqlite3_column_int64($0,0)};return id}
}
extension Wiki {func every(_ id:Int64)->[(String,String)] {let p=read(id);return p.flatMap{q in (q.kind == .fact ? q.body.components(separatedBy:" | "):Self.sentences(q.body)).map{(p[0].title,String($0.prefix(360)))}}}}
extension Wiki {
    /// Lines the usual lookup missed: pages found by meaning and by rare words, then the lines that answer the question best.
    /// The first line says what the page is about, so it stays. The rest have to earn their place.
    func fittest(_ question:String,_ notes:[Passage],_ most:Int)->[Passage] {
        guard let m=Meaning.shared,notes.count>most else{return notes}
        let rest=Array(notes.dropFirst()),fit=m.scores(question,rest.map{$0.source.dropFirst(Self.source.count)+": "+$0.text})
        // "He never finished high school" is the answer to where he studied, and it ranked below a line about a visit to Valve.
        if !fit.isEmpty,Self.has(question,#"\b(?:school|college|university|stud(?:y|ied)|educated|graduated?|degree)\b"#),let page=notes.first?.source {
            let told=rest.indices.filter{rest[$0].source==page && Self.has(rest[$0].text,#"\b(?:school|college|university|stud(?:y|ied)|educat\w+|graduated?|degree|dropped out)\b"#)}.prefix(2)
            if !told.isEmpty {return Array(notes.prefix(1)+told.map{rest[$0]}+fit.indices.filter{!told.contains($0)}.sorted{fit[$0]>fit[$1]}.prefix(most-1-told.count).map{rest[$0]})}
        }
        return fit.isEmpty ? notes:notes.prefix(1)+fit.indices.sorted{fit[$0]>fit[$1]}.prefix(most-1).map{rest[$0]}
    }
    func more(_ question:String,_ cited:[String],most:Int=8)->[Passage] {
        guard let m=Meaning.shared else{return []}
        let near=full != nil && !wide
        var ids=[Int64]();for i in cited.prefix(3).compactMap(id2)+m.pages(m.question(question),near ? 10:30,first:near ? Self.famous:nil)+searched(question,near ? 24:60) where !ids.contains(i) {ids.append(i)}
        let pool=ranked(question,ids,240),fit=m.scores(question,pool.map{$0.0+": "+$0.1})
        return fit.indices.sorted{fit[$0]>fit[$1]}.prefix(most).map{Passage(source:Self.source+pool[$0].0,text:pool[$0].1)}
    }
}
