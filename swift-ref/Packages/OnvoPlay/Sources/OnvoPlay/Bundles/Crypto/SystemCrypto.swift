#if canImport(CommonCrypto)
import CommonCrypto

/// AES-256 on independent blocks. CryptoKit has no such mode.
final class AES256 {
    private let cryptor: CCCryptorRef

    init(key: [UInt8]) throws {
        var cryptor: CCCryptorRef?
        let status = CCCryptorCreate(CCOperation(kCCEncrypt), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionECBMode),
                                     key, key.count, nil, &cryptor)
        guard status == kCCSuccess, let cryptor else { throw PlayError("unavailable") }
        self.cryptor = cryptor
    }

    deinit { CCCryptorRelease(cryptor) }

    /// - Parameter blocks: a multiple of 16 bytes.
    func encrypt(_ blocks: UnsafeRawBufferPointer) throws -> [UInt8] {
        var output = [UInt8](repeating: 0, count: blocks.count)
        var written = 0
        let status = CCCryptorUpdate(cryptor, blocks.baseAddress, blocks.count, &output, output.count, &written)
        guard status == kCCSuccess, written == blocks.count else { throw PlayError("unavailable") }
        return output
    }
}

struct HMACSHA1 {
    private var context = CCHmacContext()

    init(key: [UInt8]) { CCHmacInit(&context, CCHmacAlgorithm(kCCHmacAlgSHA1), key, key.count) }

    mutating func update(_ bytes: [UInt8]) { CCHmacUpdate(&context, bytes, bytes.count) }

    func finalize() -> [UInt8] {
        var context = context
        var code = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        CCHmacFinal(&context, &code)
        return code
    }
}
#endif
