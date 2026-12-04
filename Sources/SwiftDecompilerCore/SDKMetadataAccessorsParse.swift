extension SDKMetadataAccessors {
    /// The generated table's lines, `<name> <count> <kind>`, by name. A name
    /// may hold spaces (`(extension in AVFAudio):__C.AVAudioSession.State`),
    /// so the last two fields are read from the line's end. Scanned as bytes:
    /// splitting each line into an array and rejoining the name cost about
    /// 600M instructions on every run that read the table. A line that does
    /// not end in a count and a one-byte kind is skipped.
    static func parse(_ data: String) -> [String: Entry] {
        var table: [String: Entry] = [:]
        let space = UInt8(ascii: " "), newline = UInt8(ascii: "\n"), zero = UInt8(ascii: "0")
        var text = data
        text.withUTF8 { bytes in
            var start = 0
            while start < bytes.count {
                var end = start
                while end < bytes.count, bytes[end] != newline { end += 1 }
                defer { start = end + 1 }
                // The kind is the one byte after the line's last space.
                guard end - start >= 5, bytes[end - 2] == space, bytes[end - 1] != space else { continue }
                var countStart = end - 2
                var count = 0, scale = 1
                while countStart > start, bytes[countStart - 1] != space {
                    countStart -= 1
                    let digit = Int(bytes[countStart]) - Int(zero)
                    guard (0...9).contains(digit) else { count = -1; break }
                    count += digit * scale
                    scale *= 10
                }
                // A count of at least one digit, after a name of at least one byte.
                guard count >= 0, countStart < end - 2, countStart - 1 > start else { continue }
                let name = String(decoding: UnsafeBufferPointer(rebasing: bytes[start..<(countStart - 1)]), as: UTF8.self)
                table[name] = Entry(keyArguments: count, kind: Character(Unicode.Scalar(bytes[end - 1])))
            }
        }
        return table
    }
}
