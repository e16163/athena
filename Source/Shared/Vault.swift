import CryptoKit
import Foundation

// Scrambles saved chats and imported files with AES-256, so a copied backup or a pulled file shows nothing readable.
struct Vault {
    static let mark=Data("ATHENA1\n".utf8)
    let key:SymmetricKey
    static func sealed(_ data:Data)->Bool {data.starts(with:mark)}
    func seal(_ data:Data)throws->Data {
        guard let box=try AES.GCM.seal(data,using:key,authenticating:Self.mark).combined else{throw CryptoKitError.incorrectParameterSize}
        return Self.mark+box
    }
    // Files saved by Build 23 and earlier are plain. They are locked the next time they are saved.
    func open(_ data:Data)throws->Data {
        guard Self.sealed(data) else{return data}
        return try AES.GCM.open(AES.GCM.SealedBox(combined:data.dropFirst(Self.mark.count)),using:key,authenticating:Self.mark)
    }
    #if os(iOS)
    // The key moves to a new iPhone by direct transfer or an encrypted backup, but not through an iCloud backup.
    static func phone()throws->Vault {
        let item:[CFString:Any]=[kSecClass:kSecClassGenericPassword,kSecAttrService:"me.bdoan.kythori.chats",kSecAttrAccount:"key"]
        var found:CFTypeRef?
        let status=SecItemCopyMatching(item.merging([kSecReturnData:true]){$1} as CFDictionary,&found)
        if status==errSecSuccess,let bytes=found as? Data {return Vault(key:SymmetricKey(data:bytes))}
        guard status==errSecItemNotFound else{throw NSError(domain:NSOSStatusErrorDomain,code:Int(status))}
        let key=SymmetricKey(size:.bits256)
        let added=SecItemAdd(item.merging([kSecValueData:key.withUnsafeBytes{Data($0)},kSecAttrAccessible:kSecAttrAccessibleWhenUnlocked]){$1} as CFDictionary,nil)
        guard added==errSecSuccess else{throw NSError(domain:NSOSStatusErrorDomain,code:Int(added))}
        return Vault(key:key)
    }
    #endif
}
