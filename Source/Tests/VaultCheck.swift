// usage: swiftc -parse-as-library Shared/Vault.swift Tests/VaultCheck.swift -o /tmp/v && /tmp/v
import CryptoKit
import Foundation
@main struct VaultCheck {
    static func main() throws {
        let vault=Vault(key:SymmetricKey(size:.bits256)),text=Data(#"[{"text":"my private chat"}]"#.utf8)
        let locked=try vault.seal(text)
        precondition(Vault.sealed(locked) && locked.range(of:Data("private".utf8))==nil)
        let opened=try vault.open(locked),older=try vault.open(text),again=try vault.seal(text)
        precondition(opened==text && older==text) // files from older builds are plain
        precondition(again != locked) // never the same twice
        for (name,bad) in [("another key",{try Vault(key:SymmetricKey(size:.bits256)).open(locked)}),("one changed byte",{var b=locked;b[b.count-20]^=1;return try vault.open(b)}),("cut short",{try vault.open(locked.dropLast(5))}),("nothing after the mark",{try vault.open(Vault.mark)})] as [(String,()throws->Data)] {
            do {_=try bad();preconditionFailure("opened with "+name)} catch is CryptoKitError {}
        }
        print("vault checks passed")
    }
}
