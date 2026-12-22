import Foundation
@main struct CheckPlaces {
 static func main(){
    let lib=LocalPlaces(root:URL(fileURLWithPath:FileManager.default.currentDirectoryPath),extra:nil)
    precondition(lib.rows.count==102)
    let q="where are hangry joes locations around me"
    precondition(lib.search(q,origin:nil)?.contains("ZIP code")==true)
    for code in ["22101","30332","11224","98101"] {
        let result=lib.search(q+" "+code,origin:nil)!
        print(code,result.split(separator:"\n").prefix(3))
        precondition(result.contains("Closest saved"))
    }
    precondition(lib.search("Explain vectors",origin:nil)==nil)
    precondition(lib.search("Where is a bookshop near me",origin:nil)==nil)
    precondition(lib.search("Which restaurants are near me?",origin:lib.zip("22101"))?.contains("Closest saved")==true)
 }
}
