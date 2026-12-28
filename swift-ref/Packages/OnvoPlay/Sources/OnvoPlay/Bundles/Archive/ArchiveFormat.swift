import Foundation

/// The container of a game's files: a ZIP with one entry called `data`, stored without
/// compression and encrypted the WinZip way (AE-2 with AES-256). The files lie in it one after
/// the other; their names and sizes are only in the `GameArchive`.
///
/// Reading and writing both follow what is declared here.
///
///     local header   30 bytes, "data", extra field with the kind of encryption
///     salt           16 bytes
///     verifier        2 bytes, tells a wrong key early
///     ciphertext     as long as the files together
///     code           10 bytes, the start of HMAC-SHA1 over the ciphertext
///     directory      46 bytes, "data", the same extra field; the only place with reliable sizes
///     end            22 bytes, points at the directory
enum ArchiveFormat {
    static let saltBytes = 16
    static let verifierBytes = 2
    static let codeBytes = 10
    /// What the server allows an archive to be larger than its files.
    static let maximumOverhead = 1024
    static let keyRounds = 1000

    private static let entryName = Array("data".utf8)
    private static let localSignature: UInt32 = 0x0403_4B50
    private static let directorySignature: UInt32 = 0x0201_4B50
    private static let endSignature: UInt32 = 0x0605_4B50
    private static let localHeaderBytes = 30
    private static let directoryBytes = 46
    private static let endBytes = 22
    /// The compression method of an encrypted entry. The real one stands in the extra field.
    private static let encryptedMethod: UInt16 = 99
    private static let encryptionField: UInt16 = 0x9901
    /// Version 2 of the scheme, "AE", 256 bit, stored.
    private static let encryption: [UInt8] = [2, 0, UInt8(ascii: "A"), UInt8(ascii: "E"), 3, 0, 0]
    private static let encryptedFlag: UInt16 = 1

    static func isKey(_ key: String) -> Bool { SHA256Digest.isValid(key) }

    // MARK: Reading

    /// Finds the encrypted data. Nothing in the file is believed before it fits with the rest.
    /// - Parameter plainBytes: what the entry has to hold.
    /// - Returns: where the salt begins.
    static func locateData(in file: ReadableFile, plainBytes: Int) throws -> Int {
        let tailStart = max(0, file.size - maximumOverhead)
        let tail = try ByteRecord(file.read(at: tailStart, count: file.size - tailStart))
        let end = try findEnd(in: tail)
        let encryptedBytes = plainBytes + saltBytes + verifierBytes + codeBytes
        let directory = Int(try tail.uint32(at: end + 16)) - tailStart
        // One entry on one disk, and its record ends where the end record begins.
        guard try tail.uint32(at: end + 4) == 0, try tail.uint16(at: end + 8) == 1, try tail.uint16(at: end + 10) == 1,
              directory >= 0, directory + Int(try tail.uint32(at: end + 12)) == end,
              try tail.uint32(at: directory) == directorySignature,
              try tail.uint16(at: directory + 8) & encryptedFlag != 0, try tail.uint16(at: directory + 10) == encryptedMethod,
              Int(try tail.uint32(at: directory + 20)) == encryptedBytes, Int(try tail.uint32(at: directory + 24)) == plainBytes
        else { throw PlayError("wrong_release") }

        let nameBytes = Int(try tail.uint16(at: directory + 28)), extraBytes = Int(try tail.uint16(at: directory + 30))
        let name = directory + directoryBytes, extra = name + nameBytes
        guard extra + extraBytes + Int(try tail.uint16(at: directory + 32)) == end,
              try tail.bytes(at: name, count: nameBytes).elementsEqual(entryName),
              try isEncryptedAsExpected(tail.bytes(at: extra, count: extraBytes)) else { throw PlayError("wrong_release") }

        let local = Int(try tail.uint32(at: directory + 42))
        guard local <= maximumOverhead, local + localHeaderBytes <= file.size else { throw PlayError("wrong_release") }
        let header = try ByteRecord(file.read(at: local, count: localHeaderBytes))
        // Its name and extra field may have other lengths than in the directory. Its sizes may be missing.
        let data = local + localHeaderBytes + Int(try header.uint16(at: 26)) + Int(try header.uint16(at: 28))
        guard try header.uint32(at: 0) == localSignature, try header.uint16(at: 8) == encryptedMethod,
              data + encryptedBytes <= tailStart + directory else { throw PlayError("wrong_release") }
        return data
    }

    /// The record is the last thing in the file, except for a comment whose length it knows.
    private static func findEnd(in tail: ByteRecord) throws -> Int {
        var start = tail.count - endBytes
        while start >= 0 {
            if try tail.uint32(at: start) == endSignature,
               start + endBytes + Int(try tail.uint16(at: start + 20)) == tail.count { return start }
            start -= 1
        }
        throw PlayError("wrong_release")
    }

    private static func isEncryptedAsExpected(_ extra: ArraySlice<UInt8>) throws -> Bool {
        let fields = ByteRecord(Array(extra))
        var start = 0
        while start + 4 <= fields.count {
            let length = Int(try fields.uint16(at: start + 2))
            if try fields.uint16(at: start) == encryptionField {
                return try fields.bytes(at: start + 4, count: length).elementsEqual(encryption)
            }
            start += 4 + length
        }
        return false
    }

    // MARK: Writing

    /// Everything before the salt.
    static func opening(plainBytes: Int) -> [UInt8] {
        littleEndian(localSignature) + common(plainBytes: plainBytes) + entryName + extraField
    }

    /// Everything after the code.
    static func closing(plainBytes: Int) -> [UInt8] {
        let start = opening(plainBytes: plainBytes).count + encryptedBytes(plainBytes)
        // Written by version 5.1 of the format, no comment, first disk, no attributes, at the start of the file.
        let directory = littleEndian(directorySignature) + littleEndian(UInt16(51)) + common(plainBytes: plainBytes)
            + [UInt8](repeating: 0, count: 14) + entryName + extraField
        return directory + littleEndian(endSignature) + littleEndian(UInt32(0)) + littleEndian(UInt16(1)) + littleEndian(UInt16(1))
            + littleEndian(UInt32(directory.count)) + littleEndian(UInt32(start)) + littleEndian(UInt16(0))
    }

    /// The part that is the same in both headers.
    private static func common(plainBytes: Int) -> [UInt8] {
        let firstOfJanuary1980: UInt32 = 0x0021_0000
        // The checksum stays empty: with this kind of encryption the code takes its place.
        return littleEndian(UInt16(51)) + littleEndian(encryptedFlag) + littleEndian(encryptedMethod)
            + littleEndian(firstOfJanuary1980) + littleEndian(UInt32(0))
            + littleEndian(UInt32(encryptedBytes(plainBytes))) + littleEndian(UInt32(plainBytes))
            + littleEndian(UInt16(entryName.count)) + littleEndian(UInt16(extraField.count))
    }

    private static var extraField: [UInt8] {
        littleEndian(encryptionField) + littleEndian(UInt16(encryption.count)) + encryption
    }

    private static func encryptedBytes(_ plainBytes: Int) -> Int { saltBytes + verifierBytes + plainBytes + codeBytes }

    private static func littleEndian(_ value: some FixedWidthInteger) -> [UInt8] {
        withUnsafeBytes(of: value.littleEndian, Array.init)
    }
}

/// Numbers at places that a stranger's file names, so every access is checked.
private struct ByteRecord {
    private let content: [UInt8]

    init(_ content: [UInt8]) { self.content = content }

    var count: Int { content.count }

    func bytes(at start: Int, count: Int) throws -> ArraySlice<UInt8> {
        guard start >= 0, count >= 0, start <= content.count - count else { throw PlayError("wrong_release") }
        return content[start ..< start + count]
    }

    func uint16(at start: Int) throws -> UInt16 {
        try bytes(at: start, count: 2).reversed().reduce(0) { $0 << 8 | UInt16($1) }
    }

    func uint32(at start: Int) throws -> UInt32 {
        try bytes(at: start, count: 4).reversed().reduce(0) { $0 << 8 | UInt32($1) }
    }
}
