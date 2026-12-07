import Foundation

/// Leading time phrase in Chinese or English.
/// "明天下午3点 回电话" and "tomorrow 3pm call mom" both yield a date plus a title.
/// If the text does not start with a time, the caller keeps the whole string and no due date.
enum NaturalTime {
    struct Result: Equatable {
        var date: Date
        var title: String
    }

    static func parseLeading(
        _ input: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Result? {
        let normalized = normalize(input)
        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var parser = Parser(text: trimmed, now: now, calendar: calendar)
        guard parser.consumeWhen(), let date = parser.resolvedDate() else { return nil }
        return Result(date: date, title: parser.remainderTitle(fallback: trimmed))
    }

    private static func normalize(_ input: String) -> String {
        var output = ""
        for scalar in input.unicodeScalars {
            if (0xFF10...0xFF19).contains(scalar.value) {
                output.append(Character(UnicodeScalar(scalar.value - 0xFF10 + 48)!))
            } else if scalar.value == 0x3000 {
                output.append(" ")
            } else {
                output.append(Character(scalar))
            }
        }
        return output
    }
}

private enum DayPeriod {
    case lateNight
    case morning
    case noon
    case afternoon
    case evening

    var defaultHour: Int {
        switch self {
        case .lateNight: return 5
        case .morning: return 9
        case .noon: return 12
        case .afternoon: return 15
        case .evening: return 19
        }
    }

    func apply(to hour: Int) -> Int {
        switch self {
        case .lateNight, .morning:
            return hour == 12 ? 0 : hour
        case .noon, .afternoon, .evening:
            return hour < 12 ? hour + 12 : hour
        }
    }
}

private enum WeekScope {
    /// Soonest matching weekday, including today.
    case upcoming
    /// Soonest matching weekday strictly after today. Used for English "next".
    case strictlyFuture
    /// Weekday inside the current Monday-based week. Used for Chinese "这周".
    case thisWeek
    /// Same weekday in the next Monday-based week. Used for Chinese "下周".
    case nextWeek
    case weekAfter
}

private struct Parser {
    let chars: [Character]
    var index = 0
    let now: Date
    let calendar: Calendar

    var day: Date?
    var hour: Int?
    var minute: Int?
    var period: DayPeriod?

    init(text: String, now: Date, calendar: Calendar) {
        chars = Array(text)
        self.now = now
        self.calendar = calendar
    }

    mutating func consumeWhen() -> Bool {
        var consumed = false
        for _ in 0..<8 {
            let before = index
            skipSpaces()
            if day == nil, consumeDay() {
                consumed = true
                continue
            }
            if period == nil, consumePeriod() {
                consumed = true
                continue
            }
            if hour == nil, consumeClock() {
                consumed = true
                continue
            }
            index = before
            break
        }
        return consumed && (day != nil || hour != nil || period != nil)
    }

    func resolvedDate() -> Date? {
        let base = day ?? calendar.startOfDay(for: now)
        var resolvedHour = hour
        var resolvedMinute = minute ?? 0
        if let period {
            if let hour {
                resolvedHour = period.apply(to: hour)
            } else {
                resolvedHour = period.defaultHour
                resolvedMinute = 0
            }
        }
        if resolvedHour == nil {
            guard day != nil else { return nil }
            resolvedHour = 9
            resolvedMinute = 0
        }
        var parts = calendar.dateComponents([.year, .month, .day], from: base)
        parts.hour = resolvedHour
        parts.minute = resolvedMinute
        parts.second = 0
        return calendar.date(from: parts)
    }

    func remainderTitle(fallback: String) -> String {
        var cursor = index
        let punctuation = Set<Character>(" ，,。:：-—、")
        while cursor < chars.count, punctuation.contains(chars[cursor]) || chars[cursor] == " " {
            cursor += 1
        }
        let title = String(chars[cursor...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? fallback : title
    }

    private var finished: Bool { index >= chars.count }

    private func peek(_ offset: Int = 0) -> Character? {
        let next = index + offset
        guard next >= 0, next < chars.count else { return nil }
        return chars[next]
    }

    private mutating func skipSpaces() {
        while let character = peek(), character == " " || character == "\t" || character == "\n" {
            index += 1
        }
    }

    private func hasPrefix(_ text: String, from start: Int) -> Bool {
        let sample = Array(text)
        guard start + sample.count <= chars.count else { return false }
        for offset in 0..<sample.count where chars[start + offset] != sample[offset] {
            return false
        }
        return true
    }

    private mutating func consumeLiteral(_ text: String) -> Bool {
        skipSpaces()
        guard hasPrefix(text, from: index) else { return false }
        index += text.count
        return true
    }

    private func isASCIILetter(_ character: Character) -> Bool {
        guard let value = character.asciiValue else { return false }
        return (65...90).contains(value) || (97...122).contains(value)
    }

    private mutating func consumeWord(_ word: String) -> Bool {
        skipSpaces()
        let sample = Array(word.lowercased())
        guard index + sample.count <= chars.count else { return false }
        for offset in 0..<sample.count {
            let current = String(chars[index + offset]).lowercased()
            if current != String(sample[offset]) { return false }
        }
        let after = index + sample.count
        if after < chars.count, isASCIILetter(chars[after]) { return false }
        index = after
        return true
    }

    private mutating func consumeDay() -> Bool {
        if consumeRelativeDay() { return true }
        if consumeChineseWeekday() { return true }
        if consumeEnglishWeekday() { return true }
        return false
    }

    private mutating func consumeRelativeDay() -> Bool {
        let phrases: [(String, Int, DayPeriod?)] = [
            ("大后天", 3, nil),
            ("后天", 2, nil),
            ("明天", 1, nil),
            ("昨天", -1, nil),
            ("今晚", 0, .evening),
            ("今夜", 0, .evening),
            ("今早", 0, .morning),
            ("明早", 1, .morning),
            ("明晚", 1, .evening),
            ("今天", 0, nil),
            ("tomorrow", 1, nil),
            ("yesterday", -1, nil),
            ("tonight", 0, .evening),
            ("today", 0, nil)
        ]
        let start = index
        for phrase in phrases {
            index = start
            let matched = phrase.0.allSatisfy(\.isASCII) ? consumeWord(phrase.0) : consumeLiteral(phrase.0)
            if matched {
                let today = calendar.startOfDay(for: now)
                day = calendar.date(byAdding: .day, value: phrase.1, to: today)
                if period == nil { period = phrase.2 }
                return true
            }
        }
        index = start
        return false
    }

    private mutating func consumeChineseWeekday() -> Bool {
        let start = index
        skipSpaces()
        var scope = WeekScope.upcoming
        if hasPrefix("下下", from: index) {
            index += 2
            scope = .weekAfter
        } else if hasPrefix("下", from: index) {
            index += 1
            scope = .nextWeek
        } else if hasPrefix("这", from: index) || hasPrefix("這", from: index) {
            index += 1
            scope = .thisWeek
        }
        skipSpaces()
        let unitStart = index
        if hasPrefix("星期", from: index) {
            index += 2
        } else if hasPrefix("礼拜", from: index) {
            index += 2
        } else if hasPrefix("周", from: index) {
            index += 1
        } else {
            index = start
            return false
        }
        if unitStart == index {
            index = start
            return false
        }
        skipSpaces()
        guard let character = peek(), let weekday = chineseWeekday(character) else {
            index = start
            return false
        }
        index += 1
        day = date(forWeekday: weekday, scope: scope)
        return true
    }

    private func chineseWeekday(_ character: Character) -> Int? {
        switch character {
        case "日", "天": return 1
        case "一": return 2
        case "二": return 3
        case "三": return 4
        case "四": return 5
        case "五": return 6
        case "六": return 7
        default: return nil
        }
    }

    private mutating func consumeEnglishWeekday() -> Bool {
        let names: [(String, Int)] = [
            ("sunday", 1), ("monday", 2), ("tuesday", 3), ("wednesday", 4),
            ("thursday", 5), ("saturday", 7), ("friday", 6),
            ("tues", 3), ("thurs", 5), ("thur", 5),
            ("sun", 1), ("mon", 2), ("tue", 3), ("wed", 4),
            ("thu", 5), ("fri", 6), ("sat", 7)
        ]
        let start = index
        skipSpaces()
        var scope = WeekScope.upcoming
        if consumeWord("next") {
            scope = .strictlyFuture
        } else if consumeWord("this") {
            scope = .upcoming
        }
        let saved = index
        for name in names {
            index = saved
            if consumeWord(name.0) {
                day = date(forWeekday: name.1, scope: scope)
                return true
            }
        }
        index = start
        return false
    }

    private func date(forWeekday weekday: Int, scope: WeekScope) -> Date {
        let today = calendar.startOfDay(for: now)
        switch scope {
        case .upcoming, .strictlyFuture:
            let current = calendar.component(.weekday, from: today)
            var delta = weekday - current
            if scope == .upcoming {
                if delta < 0 { delta += 7 }
            } else if delta <= 0 {
                delta += 7
            }
            return calendar.date(byAdding: .day, value: delta, to: today) ?? today
        case .thisWeek, .nextWeek, .weekAfter:
            let current = calendar.component(.weekday, from: today)
            let fromMonday = (current + 5) % 7
            let monday = calendar.date(byAdding: .day, value: -fromMonday, to: today) ?? today
            let weekShift: Int
            switch scope {
            case .nextWeek: weekShift = 7
            case .weekAfter: weekShift = 14
            default: weekShift = 0
            }
            let weekStart = calendar.date(byAdding: .day, value: weekShift, to: monday) ?? monday
            let offset = weekday == 1 ? 6 : weekday - 2
            return calendar.date(byAdding: .day, value: offset, to: weekStart) ?? today
        }
    }

    private mutating func consumePeriod() -> Bool {
        let phrases: [(String, DayPeriod)] = [
            ("凌晨", .lateNight),
            ("早上", .morning),
            ("上午", .morning),
            ("中午", .noon),
            ("下午", .afternoon),
            ("傍晚", .evening),
            ("晚上", .evening),
            ("morning", .morning),
            ("afternoon", .afternoon),
            ("evening", .evening),
            ("noon", .noon)
        ]
        let start = index
        for phrase in phrases {
            index = start
            let matched = phrase.0.allSatisfy(\.isASCII) ? consumeWord(phrase.0) : consumeLiteral(phrase.0)
            if matched {
                period = phrase.1
                return true
            }
        }
        index = start
        return false
    }

    private mutating func consumeClock() -> Bool {
        let start = index
        if consumeChineseClock() { return true }
        index = start
        if consumeEnglishClock() { return true }
        index = start
        return false
    }

    private mutating func consumeChineseClock() -> Bool {
        let start = index
        skipSpaces()
        guard let value = readHourToken() else {
            index = start
            return false
        }
        skipSpaces()
        guard peek() == "点" || peek() == "时" || peek() == "時" else {
            index = start
            return false
        }
        index += 1
        skipSpaces()
        var minuteValue = 0
        if peek() == "半" {
            index += 1
            minuteValue = 30
        } else if let minutes = readHourToken() {
            minuteValue = minutes
            skipSpaces()
            if peek() == "分" { index += 1 }
        }
        guard value >= 0, value <= 24, minuteValue >= 0, minuteValue < 60 else {
            index = start
            return false
        }
        hour = value == 24 ? 0 : value
        minute = minuteValue
        return true
    }

    private mutating func consumeEnglishClock() -> Bool {
        let start = index
        skipSpaces()
        let hadAt = consumeWord("at")
        if hadAt { skipSpaces() }
        guard let value = readArabic(maxDigits: 2) else {
            index = start
            return false
        }
        var minuteValue = 0
        var hadColon = false
        if peek() == ":" || peek() == "：" {
            index += 1
            hadColon = true
            guard let minutes = readArabic(maxDigits: 2), minutes < 60 else {
                index = start
                return false
            }
            minuteValue = minutes
        }
        skipSpaces()
        let ampm = consumeMeridiem()
        if ampm == nil && !hadColon && !hadAt {
            index = start
            return false
        }
        if let ampm {
            guard value >= 1, value <= 12 else {
                index = start
                return false
            }
            if period == nil { period = ampm }
            hour = value
            minute = minuteValue
            return true
        }
        guard value <= 23 else {
            index = start
            return false
        }
        hour = value
        minute = minuteValue
        return true
    }

    private mutating func consumeMeridiem() -> DayPeriod? {
        let start = index
        if consumeWord("a.m.") || consumeWord("am") { return .morning }
        index = start
        if consumeWord("p.m.") || consumeWord("pm") { return .afternoon }
        index = start
        return nil
    }

    private mutating func readHourToken() -> Int? {
        if let arabic = readArabic(maxDigits: 2) { return arabic }
        return readChineseNumber()
    }

    private mutating func readArabic(maxDigits: Int) -> Int? {
        let start = index
        var digits = ""
        while digits.count < maxDigits, let character = peek(), let digit = arabicDigit(character) {
            digits.append(digit)
            index += 1
        }
        guard let value = Int(digits) else {
            index = start
            return nil
        }
        return value
    }

    private func arabicDigit(_ character: Character) -> Character? {
        guard let value = character.asciiValue, (48...57).contains(value) else { return nil }
        return character
    }

    private mutating func readChineseNumber() -> Int? {
        let start = index
        let digits: [Character: Int] = [
            "零": 0, "〇": 0, "一": 1, "二": 2, "两": 2, "三": 3,
            "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9
        ]
        if peek() == "十" {
            index += 1
            if let character = peek(), let unit = digits[character] {
                index += 1
                return 10 + unit
            }
            return 10
        }
        guard let character = peek(), let ten = digits[character] else {
            index = start
            return nil
        }
        index += 1
        if peek() == "十" {
            index += 1
            if let unitCharacter = peek(), let unit = digits[unitCharacter] {
                index += 1
                return ten * 10 + unit
            }
            return ten * 10
        }
        return ten
    }
}

private extension Character {
    var isASCII: Bool {
        unicodeScalars.allSatisfy { $0.isASCII }
    }
}
