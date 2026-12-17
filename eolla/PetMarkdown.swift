import SwiftUI

// 공지 본문 마크다운(EOLLA-339). 규칙의 원본은 eolla-server docs/api.md의 "공지 본문 마크다운"이고,
// 관리자 페이지 미리보기(eolla-admin src/markdown.tsx)와 같은 순서로 읽는다. 규칙을 바꾸면 세 곳을 같이 고친다.
// Apple의 마크다운 해석(AttributedString(markdown:))은 쓰지 않는다. 그림, 자동 링크, 밑줄 기울임처럼 관리자 미리보기와 다르게
// 그려지는 문법이 있어서다. 여기에 없는 문법은 글자 그대로 보인다.
nonisolated enum PetMarkdown {
    enum Block: Equatable {
        case heading(level: Int, text: String)
        case paragraph([String])
        case bullets([String])
        case numbers(start: Int, items: [String])
        case quote([String])
        case rule
    }

    // 줄 단위로 읽는다. 빈 줄은 묶음을 끝낸다.
    static func blocks(_ source: String) -> [Block] {
        var blocks: [Block] = []
        var open: Block?
        func close() { if let block = open { blocks.append(block) }; open = nil }
        let text = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        for raw in text.components(separatedBy: "\n") {
            let line = raw.replacing(/\s+$/, with: "")
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { close(); continue }
            if line.wholeMatch(of: /\s*-{3,}\s*/) != nil { close(); blocks.append(.rule); continue }
            if let match = line.wholeMatch(of: /(#{1,3}) +(.+)/) {
                close(); blocks.append(.heading(level: match.1.count, text: String(match.2).trimmingCharacters(in: .whitespaces))); continue
            }
            if let match = line.wholeMatch(of: /\s*[-*] +(.+)/) {
                let item = String(match.1).trimmingCharacters(in: .whitespaces)
                if case .bullets(let items) = open { open = .bullets(items + [item]) } else { close(); open = .bullets([item]) }
                continue
            }
            if let match = line.wholeMatch(of: /\s*(\d{1,9})\. +(.+)/) {
                let item = String(match.2).trimmingCharacters(in: .whitespaces)
                if case .numbers(let start, let items) = open { open = .numbers(start: start, items: items + [item]) } else { close(); open = .numbers(start: Int(match.1) ?? 1, items: [item]) }
                continue
            }
            if let match = line.wholeMatch(of: /\s*> ?(.*)/) {
                let item = String(match.1)
                if case .quote(let lines) = open { open = .quote(lines + [item]) } else { close(); open = .quote([item]) }
                continue
            }
            if case .paragraph(let lines) = open { open = .paragraph(lines + [trimmed]) } else { close(); open = .paragraph([trimmed]) }
        }
        close()
        return blocks
    }

    indirect enum Inline: Equatable {
        case text(String)
        case code(String)
        case strong([Inline])
        case em([Inline])
        case strike([Inline])
        case link(URL?, [Inline])
    }

    // 링크는 https와 mailto만 누를 수 있다. 그 밖의 주소는 글만 남긴다.
    static func safeURL(_ text: String) -> URL? {
        guard text.wholeMatch(of: /(?i)(https:\/\/|mailto:)\S+/) != nil else { return nil }
        return URL(string: text)
    }

    // 왼쪽부터 한 글자씩 본다. 코드, 링크, 굵게(**), 취소선(~~), 기울임(*) 순서로 맞춰 보고, 닫는 표시가 없으면 글자 그대로 둔다.
    static func inline(_ text: String) -> [Inline] {
        let chars = Array(text)
        var nodes: [Inline] = []
        var buffer = ""
        func flush() { if !buffer.isEmpty { nodes.append(.text(buffer)) }; buffer = "" }
        func find(_ token: [Character], from start: Int) -> Int? {
            guard start <= chars.count - token.count else { return nil }
            for index in start...(chars.count - token.count) where Array(chars[index..<index + token.count]) == token { return index }
            return nil
        }
        func starts(_ token: String, at index: Int) -> Bool {
            let token = Array(token)
            return index + token.count <= chars.count && Array(chars[index..<index + token.count]) == token
        }
        var index = 0
        while index < chars.count {
            if chars[index] == "`", let end = find(["`"], from: index + 1), end > index + 1 {
                flush(); nodes.append(.code(String(chars[index + 1..<end]))); index = end + 1; continue
            }
            if chars[index] == "[", let close = find(["]", "("], from: index + 1), close > index + 1,
               let end = find([")"], from: close + 2), end > close + 2 {
                flush()
                let url = safeURL(String(chars[close + 2..<end]).trimmingCharacters(in: .whitespaces))
                nodes.append(.link(url, inline(String(chars[index + 1..<close]))))
                index = end + 1
                continue
            }
            let pair: String? = starts("**", at: index) ? "**" : starts("~~", at: index) ? "~~" : chars[index] == "*" ? "*" : nil
            if let pair, let end = find(Array(pair), from: index + pair.count), end > index {
                let inner = String(chars[index + pair.count..<end])
                if !inner.trimmingCharacters(in: .whitespaces).isEmpty, inner == inner.trimmingCharacters(in: .whitespaces) {
                    flush()
                    let children = inline(inner)
                    nodes.append(pair == "**" ? .strong(children) : pair == "~~" ? .strike(children) : .em(children))
                    index = end + pair.count
                    continue
                }
            }
            buffer.append(chars[index])
            index += 1
        }
        flush()
        return nodes
    }
}

// 공지 본문을 그린다. 글꼴은 앱 글꼴(PetFont)이고 굵게, 기울임, 코드, 링크는 글자 조각마다 글꼴과 색을 바꿔 그린다.
// 링크를 누르면 기본 브라우저나 메일 앱이 열린다(Text의 링크 동작).
struct PetMarkdownView: View {
    let source: String
    var size: CGFloat = 15

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.9) {
            ForEach(Array(PetMarkdown.blocks(source).enumerated()), id: \.offset) { _, block in
                view(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tint(HabitatStyle.gold)
        .textSelection(.enabled)
    }

    @ViewBuilder private func view(_ block: PetMarkdown.Block) -> some View {
        switch block {
        case .heading(let level, let text):
            let heading = level == 1 ? size + 7 : level == 2 ? size + 4 : size + 2
            Text(Self.styled(PetMarkdown.inline(text), size: heading, weight: .bold))
                .lineSpacing(heading * 0.2)
                .padding(.top, level == 1 ? size * 0.7 : size * 0.4)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let lines):
            Text(Self.lines(lines, size: size)).lineSpacing(size * 0.45).fixedSize(horizontal: false, vertical: true)
        case .bullets(let items):
            VStack(alignment: .leading, spacing: size * 0.4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: size * 0.6) {
                        Circle().fill(HabitatStyle.ink.opacity(0.7)).frame(width: size * 0.32, height: size * 0.32)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] + size * 0.04 }
                            .accessibilityHidden(true)
                        Text(Self.styled(PetMarkdown.inline(item), size: size)).lineSpacing(size * 0.4).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, size * 0.2)
                }
            }
        case .numbers(let start, let items):
            VStack(alignment: .leading, spacing: size * 0.4) {
                ForEach(Array(items.enumerated()), id: \.offset) { offset, item in
                    HStack(alignment: .firstTextBaseline, spacing: size * 0.5) {
                        Text(verbatim: "\(start + offset).").font(PetFont.font(size, .semibold)).monospacedDigit()
                            .foregroundStyle(HabitatStyle.ink.opacity(0.7)).frame(minWidth: size * 1.2, alignment: .trailing)
                        Text(Self.styled(PetMarkdown.inline(item), size: size)).lineSpacing(size * 0.4).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .quote(let lines):
            HStack(alignment: .top, spacing: size * 0.8) {
                RoundedRectangle(cornerRadius: 1.5).fill(HabitatStyle.gold).frame(width: 3).accessibilityHidden(true)
                Text(Self.lines(lines, size: size)).lineSpacing(size * 0.4).foregroundStyle(HabitatStyle.ink.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .fixedSize(horizontal: false, vertical: true)
        case .rule:
            Rectangle().fill(.white.opacity(0.14)).frame(height: 1).padding(.vertical, size * 0.3).accessibilityHidden(true)
        }
    }

    private static func lines(_ lines: [String], size: CGFloat) -> AttributedString {
        var result = AttributedString()
        for (index, line) in lines.enumerated() {
            if index > 0 { result += AttributedString("\n") }
            result += styled(PetMarkdown.inline(line), size: size)
        }
        return result
    }

    // 글자 조각마다 글꼴과 꾸밈을 붙여 하나로 잇는다.
    static func styled(_ nodes: [PetMarkdown.Inline], size: CGFloat, weight: Font.Weight = .regular, italic: Bool = false, strike: Bool = false) -> AttributedString {
        var result = AttributedString()
        for node in nodes {
            switch node {
            case .text(let text):
                var piece = AttributedString(text)
                let font = PetFont.font(size, weight)
                piece.font = italic ? font.italic() : font
                if strike { piece.strikethroughStyle = .single }
                result += piece
            case .code(let text):
                var piece = AttributedString(text)
                piece.font = .system(size: size * 0.9, weight: .regular, design: .monospaced)
                piece.backgroundColor = .white.opacity(0.1)
                result += piece
            case .strong(let children):
                result += styled(children, size: size, weight: .bold, italic: italic, strike: strike)
            case .em(let children):
                result += styled(children, size: size, weight: weight, italic: true, strike: strike)
            case .strike(let children):
                result += styled(children, size: size, weight: weight, italic: italic, strike: true)
            case .link(let url, let children):
                var piece = styled(children, size: size, weight: weight, italic: italic, strike: strike)
                if let url {
                    piece.link = url
                    piece.foregroundColor = HabitatStyle.gold
                    piece.underlineStyle = .single
                }
                result += piece
            }
        }
        return result
    }
}

#Preview("공지 본문") {
    ScrollView {
        PetMarkdownView(source: """
        # 1.3.0 업데이트
        이벤트 화면이 생겼어요. **굵게**, *기울임*, ~~취소선~~, `코드`도 씁니다.
        같은 문단의 다음 줄이에요.

        ## 새로 생긴 것
        - 이벤트 화면
        - **공지사항**을 앱에서 봐요
        1. 첫째
        2. 둘째

        > 인용한 글이에요.

        ---
        자세한 것은 [홈페이지](https://eolla.hidly.dev)에서 보세요. [이상한 주소](javascript:alert(1))는 글만 남아요.
        """)
        .padding(32)
    }
    .frame(width: 640, height: 640).background(HabitatStyle.paper).foregroundStyle(HabitatStyle.ink)
}
