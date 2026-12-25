import Foundation
import CoreLocation

struct Place:Codable {
    let name:String,address:String,category:String
    let lat:Double,lon:Double
    var valid:Bool {
        !name.isEmpty && !address.isEmpty && name.count<=120 && address.count<=250 && category.count<=120 && abs(lat)<=90 && abs(lon)<=180
    }
}

struct LocalPlaces {
    let rows:[Place]
    let zipFile:URL?
    #if ATHENA_LAB
    static let extraURL=URL.applicationSupportDirectory.appending(path:"AthenaLab/places.json")
    #else
    static let extraURL=URL.applicationSupportDirectory.appending(path:"KythoriLocal/places.json")
    #endif
    static func read(_ url:URL)throws->[Place] {
        guard let n=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize,n<=4_000_000 else {throw CocoaError(.fileReadTooLarge)}
        let places=try JSONDecoder().decode([Place].self,from:Data(contentsOf:url))
        guard !places.isEmpty,places.count<=15000,places.allSatisfy(\.valid) else{throw CocoaError(.fileReadCorruptFile)}
        return places
    }
    init(root:URL?=Bundle.main.resourceURL,extra:URL?=Self.extraURL){
        zipFile=root?.appending(path:"Postal.tsv")
        let original=root.flatMap{try? Self.read($0.appending(path:"Places.json"))} ?? []
        rows=original+(extra.flatMap{try? Self.read($0)} ?? [])
    }
    func zip(_ code:String)->CLLocation? {
        guard let zipFile,let data=try? String(contentsOf:zipFile,encoding:.utf8) else{return nil}
        guard let start=data.range(of:"^"+code+"\t",options:.regularExpression)?.upperBound ?? data.range(of:"\n"+code+"\t")?.upperBound else{return nil}
        let parts=data[start...].prefix{$0 != "\n"}.split(separator:"\t")
        guard parts.count==4,let x=Double(parts[2]),let y=Double(parts[3]) else{return nil}
        return CLLocation(latitude:x,longitude:y)
    }
    static func key(_ s:String)->[String]{
        tokens(s.lowercased().replacingOccurrences(of:"’",with:"").replacingOccurrences(of:"'",with:"")).map{word in
            let k=plain(word)
            return k.count>3 && k.hasSuffix("s") ? String(k.dropLast()):k
        }
    }
    /// The bundled list covers one chain, so "near Houston" alone must not be answered from it.
    static func names(_ query:String)->Bool {
        FileManager.default.fileExists(atPath:extraURL.path) || query.range(of:#"(?i)\bh[ae]ngr?y"#,options:.regularExpression) != nil
    }
    func search(_ query:String,origin:CLLocation?)->String? {
        let q=Self.key(query)
        let phrase=" "+q.joined(separator:" ")+" "
        let intents=["near me","nearby","near ","around me","closest","nearest","location","in my area","close to me","around here"]
        guard intents.contains(where:{phrase.contains(" "+$0.trimmingCharacters(in:.whitespaces)+" ")}) else{return nil}
        let code=q.first{$0.count==5 && $0.allSatisfy(\.isNumber)}
        let stop=Set(Self.key("i m my are there where is the which what any all of list give find show tell do you have some a an can get how far away from me near nearby around here closest nearest to location store branch place close in area zip code please open now today right two three five best top good that serves serving for within mile walking distance"))
        let keys=Set(q).subtracting(stop).filter{!$0.allSatisfy(\.isNumber)}
        guard !keys.isEmpty else{return nil}
        let found=rows.filter{place in
            let terms=Set(Self.key(place.name+" "+place.category+" "+place.address))
            return keys.isSubset(of:terms)
        }
        guard !found.isEmpty else{return nil}
        let source="Limited offline directory · Hangry Joe’s website (Dec 21, 2026) and any imported places. Approximate straight-line distances using ZIP or city centers for chain locations. Hours and closures aren’t live."
        let point=code == nil ? origin : code.flatMap{zip($0)}
        guard let point else{return "I found \(found.count) matching listings. What US ZIP code should I measure from? You can also share a location for this search.\n\n"+source}
        let ranked=found.map{place in
            (place,point.distance(from:CLLocation(latitude:place.lat,longitude:place.lon))/1609.344)
        }.sorted{$0.1<$1.1}
        let lines=ranked.prefix(4).map{place,miles in
            let distance=miles<1 ? "under 1 mi" : "about \(Int(miles.rounded())) mi"
            return "**"+place.name+"** · "+distance+"\n"+place.address
        }
        return (["Closest saved matches"+(code.map{" to ZIP "+$0} ?? " to your shared position")]+lines+[source]).joined(separator:"\n\n")
    }
}

#if os(iOS)
@MainActor final class NearbyFix:NSObject,CLLocationManagerDelegate {
    private let manager=CLLocationManager()
    private var completion:((CLLocation?)->Void)?
    func once(_ reply:@escaping(CLLocation?)->Void) {
        completion=reply
        manager.delegate=self
        manager.desiredAccuracy=kCLLocationAccuracyKilometer
        manager.requestLocation()
    }
    nonisolated func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]){
        let latest=locations.last
        Task { @MainActor in
            let valid=latest.map{abs($0.timestamp.timeIntervalSinceNow)<300 && $0.horizontalAccuracy>=0 && $0.horizontalAccuracy<=5000} ?? false
            completion?(valid ? latest:nil);completion=nil
        }
    }
    nonisolated func locationManager(_ manager:CLLocationManager,didFailWithError error:Error){
        Task { @MainActor in completion?(nil);completion=nil }
    }
}
#endif
