import CoreGraphics
import Foundation

public struct HomeHeroMetrics: Equatable, Sendable {
    public let windowSize: CGSize
    public let gutter: CGFloat
    public let peek: CGFloat
    public let titleAir: CGFloat
    public let titleTop: CGFloat
    public let coverSize: CGFloat
    public let coverBottomMargin: CGFloat
    public let coverTop: CGFloat
    public let trackLimit: Int
    public let latinSteps: [CGFloat]
    public let cjkSteps: [CGFloat]
    public let artistSize: CGFloat
    public let trackSize: CGFloat
    public let trackLineHeight: CGFloat
    public let buttonHeight: CGFloat
    public let compact: Bool

    public init(windowSize: CGSize) {
        self.windowSize = windowSize
        compact = windowSize.width < 1000 || windowSize.height < 800
        gutter = ResonantWindowTokens.gutter(windowWidth: windowSize.width)
        peek = compact ? 104 : 173
        titleAir = compact ? 54 : 119
        titleTop = windowSize.width < 1000 ? 104 : (windowSize.height < 800 ? 124 : 156)
        coverSize = compact ? 184 : 288
        coverBottomMargin = compact ? 44 : 56
        coverTop = windowSize.height - ResonantWindowTokens.miniPlayerHeight
            - coverBottomMargin - coverSize
        trackLimit = compact ? 3 : 6
        latinSteps = compact ? [104, 84, 64, 48] : [168, 132, 104, 80]
        cjkSteps = compact ? [88, 72, 56, 40] : [144, 112, 88, 68]
        artistSize = compact ? 28 : 36
        trackSize = compact ? 18 : 20
        trackLineHeight = compact ? 26 : 28
        buttonHeight = compact ? 36 : 44
    }

    public var panelWidth: CGFloat { max(100, windowSize.width - peek) }
    public var titleWidth: CGFloat { panelWidth - titleAir }
    public var titleAvailableHeight: CGFloat { coverTop - titleTop - 24 }
    public var detailCoverSize: CGFloat { compact ? 144 : 288 }
}

public struct HomeTitleLayout: Equatable, Sendable {
    public let lines: [String]
    public let edition: String?
    public let fontSize: CGFloat
    public let lineHeight: CGFloat
    public let isCJK: Bool
    public let isTruncated: Bool
    public let usesLightWeight: Bool
}

public enum HomeTitleFitter {
    public static func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF,
                 0xF900...0xFAFF, 0xAC00...0xD7AF, 0x20000...0x323AF:
                true
            default:
                false
            }
        }
    }

    public static func split(_ title: String) -> (main: String, edition: String?) {
        var main = title
        var notes: [String] = []
        let openings: [Character: Character] = ["(": ")", "[": "]", "（": "）", "【": "】"]
        while let start = main.firstIndex(where: { openings[$0] != nil }),
              let opening = main[start...].first,
              let closing = openings[opening],
              let end = main[start...].dropFirst().firstIndex(of: closing) {
            let content = main[main.index(after: start)..<end]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !content.isEmpty { notes.append(content) }
            main.removeSubrange(start...end)
        }
        let cleaned = main.trimmingCharacters(in: .whitespacesAndNewlines)
        return (cleaned.isEmpty ? title : cleaned, notes.isEmpty ? nil : notes.joined(separator: " · "))
    }

    public static func fit(
        title: String,
        edition: String?,
        metrics: HomeHeroMetrics,
        measure: (String, CGFloat, Bool) -> CGFloat
    ) -> HomeTitleLayout {
        let isCJK = containsCJK(title)
        let steps = isCJK ? metrics.cjkSteps : metrics.latinSteps
        let hasSpaces = title.contains { $0.isWhitespace }
        let candidates = breakCandidates(in: title, isCJK: isCJK)

        for (stepIndex, size) in steps.enumerated() {
            let maxLines = stepIndex == steps.count - 1 ? 3 : 2
            let lineHeight = (size * (isCJK ? 1.08 : 0.905)).rounded()
            let minimumLines = hasSpaces ? 2 : 1
            for lineCount in minimumLines...maxLines {
                guard CGFloat(lineCount) * lineHeight + (edition == nil ? 0 : 44)
                    <= metrics.titleAvailableHeight else { continue }
                if let lines = bestLines(
                    title, count: lineCount, candidates: candidates,
                    size: size, isCJK: isCJK, maxWidth: metrics.titleWidth,
                    measure: measure) {
                    return HomeTitleLayout(
                        lines: lines, edition: edition, fontSize: size,
                        lineHeight: lineHeight, isCJK: isCJK,
                        isTruncated: false,
                        usesLightWeight: isCJK || size <= (metrics.compact ? 64 : 104))
                }
            }
        }

        let size = steps.last ?? (metrics.compact ? 48 : 80)
        let lineHeight = (size * (isCJK ? 1.08 : 0.905)).rounded()
        let editionHeight: CGFloat = edition == nil ? 0 : 44
        let availableLines = Int(((metrics.titleAvailableHeight - editionHeight) / lineHeight).rounded(.down))
        let fallback = truncate(
            title, maxLines: max(1, min(3, availableLines)), size: size, isCJK: isCJK,
            maxWidth: metrics.titleWidth, measure: measure)
        return HomeTitleLayout(
            lines: fallback.lines, edition: edition, fontSize: size,
            lineHeight: lineHeight,
            isCJK: isCJK, isTruncated: fallback.truncated, usesLightWeight: true)
    }

    public static func fitDetail(
        title: String,
        edition: String?,
        maxWidth: CGFloat,
        compact: Bool,
        heightSafeTwoLines: Bool = false,
        measure: (String, CGFloat, Bool) -> CGFloat
    ) -> HomeTitleLayout {
        let isCJK = containsCJK(title)
        let steps: [(size: CGFloat, lines: Int)]
        if compact {
            let largeTwoLines: [(size: CGFloat, lines: Int)] = heightSafeTwoLines ? [] : [(isCJK ? 56 : 64, 2)]
            steps = (edition == nil
                ? [(isCJK ? 56 : 64, 1)] + largeTwoLines + [(isCJK ? 40 : 48, 2)]
                : [(isCJK ? 56 : 64, 1), (isCJK ? 40 : 48, 2)])
        } else {
            steps = [(isCJK ? 112 : 132, 1), (isCJK ? 68 : 80, 2)]
        }
        for step in steps {
            let candidates = breakCandidates(in: title, isCJK: isCJK)
            if let lines = bestLines(
                title, count: step.lines, candidates: candidates,
                size: step.size, isCJK: isCJK, maxWidth: maxWidth, measure: measure) {
                return HomeTitleLayout(
                    lines: lines, edition: edition, fontSize: step.size,
                    lineHeight: (step.size * (isCJK ? 1.08 : 0.905)).rounded(),
                    isCJK: isCJK, isTruncated: false,
                    usesLightWeight: isCJK || step.size <= (compact ? 64 : 104))
            }
        }
        let size = steps.last?.size ?? (compact ? 64 : 80)
        let fallback = truncate(
            title, maxLines: 2, size: size, isCJK: isCJK,
            maxWidth: maxWidth, measure: measure)
        return HomeTitleLayout(
            lines: fallback.lines, edition: edition, fontSize: size,
            lineHeight: (size * (isCJK ? 1.08 : 0.905)).rounded(),
            isCJK: isCJK, isTruncated: fallback.truncated, usesLightWeight: true)
    }

    private static func breakCandidates(in title: String, isCJK: Bool) -> [String.Index] {
        var result: [String.Index] = []
        for index in title.indices {
            let next = title.index(after: index)
            guard next < title.endIndex else { continue }
            let character = title[index]
            let following = title[next]
            if character.isWhitespace || (isCJK && containsCJK(String(following))) {
                let remaining = title[next...].filter { !$0.isWhitespace }
                if remaining.count != 1 { result.append(next) }
            }
        }
        return result
    }

    private static func bestLines(
        _ title: String,
        count: Int,
        candidates: [String.Index],
        size: CGFloat,
        isCJK: Bool,
        maxWidth: CGFloat,
        measure: (String, CGFloat, Bool) -> CGFloat
    ) -> [String]? {
        var best: (score: CGFloat, lines: [String])?
        func consider(_ cuts: [String.Index]) {
            var lines: [String] = []
            var start = title.startIndex
            for end in cuts + [title.endIndex] {
                let line = title[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !line.isEmpty else { return }
                lines.append(line)
                start = end
            }
            guard lines.count == count else { return }
            let width = lines.map { measure($0, size, isCJK) }.max() ?? 0
            guard width <= maxWidth + 0.001 else { return }
            if best == nil || width < best!.score { best = (width, lines) }
        }

        switch count {
        case 1:
            consider([])
        case 2:
            for first in candidates { consider([first]) }
        default:
            for (index, first) in candidates.enumerated() {
                for second in candidates.dropFirst(index + 1) { consider([first, second]) }
            }
        }
        return best?.lines
    }

    private static func truncate(
        _ title: String,
        maxLines: Int,
        size: CGFloat,
        isCJK: Bool,
        maxWidth: CGFloat,
        measure: (String, CGFloat, Bool) -> CGFloat
    ) -> (lines: [String], truncated: Bool) {
        isCJK
            ? truncateCharacters(title, maxLines: maxLines, size: size, isCJK: true, maxWidth: maxWidth, measure: measure)
            : truncateWords(title, maxLines: maxLines, size: size, maxWidth: maxWidth, measure: measure)
    }

    private static func truncateWords(
        _ title: String,
        maxLines: Int,
        size: CGFloat,
        maxWidth: CGFloat,
        measure: (String, CGFloat, Bool) -> CGFloat
    ) -> (lines: [String], truncated: Bool) {
        var words = title.split(whereSeparator: \.isWhitespace).map(String.init)
        var wordIndex = 0
        var lines: [String] = []
        var truncated = false

        for lineIndex in 0..<maxLines where wordIndex < words.count {
            let lastLine = lineIndex == maxLines - 1
            var line = ""
            while wordIndex < words.count {
                let candidate = line.isEmpty ? words[wordIndex] : line + " " + words[wordIndex]
                let suffix = lastLine && wordIndex + 1 < words.count ? "…" : ""
                guard measure(candidate + suffix, size, false) <= maxWidth else { break }
                line = candidate
                wordIndex += 1
            }

            if line.isEmpty {
                let word = words[wordIndex]
                var partial = ""
                for character in word {
                    let candidate = partial + String(character)
                    let suffix = lastLine ? "…" : ""
                    guard measure(candidate + suffix, size, false) <= maxWidth else { break }
                    partial = candidate
                }
                if partial.isEmpty { partial = String(word.prefix(1)) }
                let remainder = String(word.dropFirst(partial.count))
                if remainder.isEmpty { wordIndex += 1 } else { words[wordIndex] = remainder }
                line = partial
            }

            if lastLine && wordIndex < words.count {
                truncated = true
                while measure(line + "…", size, false) > maxWidth, line.contains(" ") {
                    line = line.split(separator: " ").dropLast().joined(separator: " ")
                }
                while measure(line + "…", size, false) > maxWidth, !line.isEmpty {
                    line.removeLast()
                }
                if !line.hasSuffix("…") { line += "…" }
            }
            lines.append(line)
        }
        if wordIndex < words.count { truncated = true }
        return (lines, truncated)
    }

    private static func truncateCharacters(
        _ title: String,
        maxLines: Int,
        size: CGFloat,
        isCJK: Bool,
        maxWidth: CGFloat,
        measure: (String, CGFloat, Bool) -> CGFloat
    ) -> (lines: [String], truncated: Bool) {
        let characters = Array(title)
        var cursor = 0
        var lines: [String] = []
        for lineIndex in 0..<maxLines {
            guard cursor < characters.count else { break }
            let lastLine = lineIndex == maxLines - 1
            var line = ""
            while cursor < characters.count {
                let character = String(characters[cursor])
                if lastLine && character.allSatisfy(\.isWhitespace) {
                    cursor += 1
                    continue
                }
                let candidate = line + character
                let suffix = lastLine && cursor < characters.count - 1 ? "…" : ""
                guard measure(candidate + suffix, size, isCJK) <= maxWidth else { break }
                line = candidate
                cursor += 1
            }
            if line.isEmpty, cursor < characters.count {
                line = String(characters[cursor])
                cursor += 1
            }
            lines.append(line.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        if cursor < characters.count, !lines.isEmpty {
            while measure(lines[maxLines - 1] + "…", size, isCJK) > maxWidth,
                  !lines[maxLines - 1].isEmpty {
                lines[maxLines - 1].removeLast()
            }
            lines[maxLines - 1] = lines[maxLines - 1]
                .trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        return (lines, cursor < characters.count)
    }
}

public enum HomeTrackRows {
    public struct Row: Equatable, Sendable {
        public let title: String
        public let trackIndex: Int?
        public let isMore: Bool
    }

    public static func rows(for tracks: [String], limit: Int) -> [Row] {
        guard tracks.count > limit else {
            return tracks.enumerated().map { Row(title: $0.element, trackIndex: $0.offset, isMore: false) }
        }
        let visible = tracks.prefix(max(0, limit - 1)).enumerated().map {
            Row(title: $0.element, trackIndex: $0.offset, isMore: false)
        }
        return visible + [Row(
            title: "\(tracks.count - max(0, limit - 1)) more",
            trackIndex: nil, isMore: true)]
    }
}
