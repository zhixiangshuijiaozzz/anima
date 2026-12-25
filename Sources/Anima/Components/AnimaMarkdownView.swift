import AppKit
import SwiftUI

/// Native Monochrome Pro Markdown Renderer for SwiftUI
/// Supports headings (#..####), bullet & numbered lists, blockquotes (>), fenced code blocks with copy,
/// GFM tables (|...|), horizontal rules (---), and rich inline formatting (**bold**, *italic*, `code`, links).
struct AnimaMarkdownView: View {
    let content: String
    var isUser: Bool = false
    let palette: AnimaPalette

    var body: some View {
        let blocks = MarkdownBlockParser.parse(content)
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                render(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func render(_ block: MarkdownBlock) -> some View {
        let primaryColor = isUser ? palette.onSolid : palette.body
        let titleColor = isUser ? palette.onSolid : palette.ink
        let subtleBg = isUser ? palette.onSolid.opacity(0.12) : palette.subtle

        switch block {
        case .heading(let level, let text):
            let size: CGFloat = level == 1 ? 16.5 : (level == 2 ? 15.5 : (level == 3 ? 14.5 : 14))
            inlineText(text)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(titleColor)
                .padding(.top, level <= 2 ? 4 : 2)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .paragraph(let text):
            inlineText(text)
                .font(.system(size: 14))
                .foregroundStyle(primaryColor)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .bulletList(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 7) {
                        Circle()
                            .fill(isUser ? palette.onSolid.opacity(0.75) : palette.secondary)
                            .frame(width: 4.5, height: 4.5)
                            .padding(.top, 7)
                        inlineText(item)
                            .font(.system(size: 14))
                            .foregroundStyle(primaryColor)
                            .lineSpacing(2.5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

        case .numberedList(let items):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, pair in
                    HStack(alignment: .top, spacing: 6) {
                        Text("\(pair.number).")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(isUser ? palette.onSolid.opacity(0.8) : palette.secondary)
                            .frame(minWidth: 18, alignment: .trailing)
                        inlineText(pair.text)
                            .font(.system(size: 14))
                            .foregroundStyle(primaryColor)
                            .lineSpacing(2.5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

        case .blockquote(let text):
            HStack(alignment: .top, spacing: 9) {
                Capsule()
                    .fill(isUser ? palette.onSolid.opacity(0.45) : palette.accentEdge)
                    .frame(width: 2.5)
                inlineText(text)
                    .font(.system(size: 13.5))
                    .foregroundStyle(isUser ? palette.onSolid.opacity(0.88) : palette.secondary)
                    .lineSpacing(2.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(subtleBg)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

        case .codeBlock(let language, let code):
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(language.isEmpty ? "code" : language)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(isUser ? palette.onSolid.opacity(0.7) : palette.muted)
                    Spacer()
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(code, forType: .string)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 10))
                            Text("复制")
                                .font(.system(size: 11))
                        }
                        .foregroundStyle(isUser ? palette.onSolid.opacity(0.8) : palette.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(isUser ? palette.onSolid.opacity(0.1) : palette.soft)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)

                Divider().overlay(isUser ? palette.onSolid.opacity(0.15) : palette.edge)

                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(titleColor)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(isUser ? palette.onSolid.opacity(0.12) : palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isUser ? palette.onSolid.opacity(0.16) : palette.edge, lineWidth: 0.6)
            )

        case .table(let headers, let alignments, let rows):
            let colCount = max(headers.count, rows.map(\.count).max() ?? 0)
            let borderColor = isUser ? palette.onSolid.opacity(0.20) : palette.edge
            let headerBg = isUser ? palette.onSolid.opacity(0.14) : palette.soft
            let stripeBg = subtleBg.opacity(0.55)
            // Compute balanced per-column max width so every column wraps neatly & aligns 100% straight
            let colWidths = computeColumnWidths(headers: headers, rows: rows, colCount: colCount)

            ScrollView(.horizontal, showsIndicators: true) {
                Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
                    // Header Row
                    GridRow {
                        ForEach(0..<colCount, id: \.self) { cIdx in
                            let text = cIdx < headers.count ? headers[cIdx] : ""
                            let align = cIdx < alignments.count ? alignments[cIdx] : Alignment.leading
                            let textAlign: TextAlignment = align == .center ? .center : (align == .trailing ? .trailing : .leading)
                            inlineText(text)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(titleColor)
                                .multilineTextAlignment(textAlign)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .frame(width: colWidths[cIdx], alignment: Alignment(horizontal: align.horizontal, vertical: .top))
                                .frame(maxHeight: .infinity, alignment: Alignment(horizontal: align.horizontal, vertical: .top))
                                .background(headerBg)
                                .overlay(alignment: .trailing) {
                                    if cIdx < colCount - 1 {
                                        Rectangle().fill(borderColor).frame(width: 0.75)
                                    }
                                }
                        }
                    }

                    // Data Rows
                    ForEach(Array(rows.enumerated()), id: \.offset) { rIdx, row in
                        GridRow {
                            Rectangle()
                                .fill(borderColor)
                                .frame(height: 0.75)
                                .gridCellColumns(colCount)
                        }

                        GridRow {
                            ForEach(0..<colCount, id: \.self) { cIdx in
                                let val = cIdx < row.count ? row[cIdx] : ""
                                let align = cIdx < alignments.count ? alignments[cIdx] : Alignment.leading
                                let textAlign: TextAlignment = align == .center ? .center : (align == .trailing ? .trailing : .leading)
                                inlineText(val)
                                    .font(.system(size: 12.5))
                                    .foregroundStyle(primaryColor)
                                    .lineSpacing(2)
                                    .multilineTextAlignment(textAlign)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .frame(width: colWidths[cIdx], alignment: Alignment(horizontal: align.horizontal, vertical: .top))
                                    .frame(maxHeight: .infinity, alignment: Alignment(horizontal: align.horizontal, vertical: .top))
                                    .background(rIdx % 2 == 1 ? stripeBg : Color.clear)
                                    .overlay(alignment: .trailing) {
                                        if cIdx < colCount - 1 {
                                            Rectangle().fill(borderColor).frame(width: 0.75)
                                        }
                                    }
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: 0.75)
                )
            }

        case .divider:
            Rectangle()
                .fill(isUser ? palette.onSolid.opacity(0.22) : palette.edge)
                .frame(height: 1)
                .padding(.vertical, 3)
        }
    }

    private func computeColumnWidths(headers: [String], rows: [[String]], colCount: Int) -> [CGFloat] {
        guard colCount > 0 else { return [] }
        return (0..<colCount).map { col in
            var maxScore: CGFloat = 0
            if col < headers.count {
                maxScore = max(maxScore, visualCharWidth(headers[col]))
            }
            for row in rows where col < row.count {
                maxScore = max(maxScore, visualCharWidth(row[col]))
            }
            // Estimate pixel width (~13pt per CJK char + 22pt padding), clamped to clean readable bounds
            let raw = maxScore * 13.0 + 24.0
            let maxBound: CGFloat = colCount <= 2 ? 240 : (colCount == 3 ? 210 : 190)
            return min(maxBound, max(76, raw))
        }
    }

    private func visualCharWidth(_ text: String) -> CGFloat {
        // Strip inline markdown tokens for cleaner width estimation
        let cleaned = text.replacingOccurrences(of: "[*_`~]", with: "", options: .regularExpression)
        var units: CGFloat = 0
        for scalar in cleaned.unicodeScalars {
            units += scalar.value > 127 ? 1.0 : 0.56
        }
        return units
    }

    private func inlineText(_ source: String) -> Text {
        if let attr = try? AttributedString(
            markdown: source,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace,
                failurePolicy: .returnPartiallyParsedIfPossible
            )
        ) {
            return Text(attr)
        }
        return Text(source)
    }
}

// MARK: - Block-level Markdown Parser

enum MarkdownBlock {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bulletList([String])
    case numberedList([(number: String, text: String)])
    case blockquote(String)
    case codeBlock(language: String, code: String)
    case table(headers: [String], alignments: [Alignment], rows: [[String]])
    case divider
}

enum MarkdownBlockParser {
    static func parse(_ raw: String) -> [MarkdownBlock] {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        var i = 0

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // 1. Fenced Code Block
            if trimmed.hasPrefix("```") {
                let lang = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                if i < lines.count { i += 1 }
                blocks.append(.codeBlock(language: lang, code: codeLines.joined(separator: "\n")))
                continue
            }

            // 2. Horizontal Rule
            if isHorizontalRule(trimmed) {
                blocks.append(.divider)
                i += 1
                continue
            }

            // 3. Heading (# .. ####)
            if let (level, headingText) = parseHeading(trimmed) {
                blocks.append(.heading(level: level, text: headingText))
                i += 1
                continue
            }

            // 4. Table (header line + |---| separator)
            if trimmed.contains("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                let headers = splitTableRow(trimmed)
                let alignments = parseTableAlignments(lines[i + 1])
                i += 2
                var rows: [[String]] = []
                while i < lines.count {
                    let rowTrim = lines[i].trimmingCharacters(in: .whitespaces)
                    if rowTrim.isEmpty || !rowTrim.contains("|") { break }
                    rows.append(splitTableRow(rowTrim))
                    i += 1
                }
                blocks.append(.table(headers: headers, alignments: alignments, rows: rows))
                continue
            }

            // 5. Blockquote (> ...)
            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while i < lines.count {
                    let qt = lines[i].trimmingCharacters(in: .whitespaces)
                    guard qt.hasPrefix(">") else { break }
                    let stripped = String(qt.dropFirst()).trimmingCharacters(in: .whitespaces)
                    quoteLines.append(stripped)
                    i += 1
                }
                blocks.append(.blockquote(quoteLines.joined(separator: "\n")))
                continue
            }

            // 6. Bullet List (- / * / •)
            if parseBulletItem(trimmed) != nil {
                var items: [String] = []
                while i < lines.count {
                    let bt = lines[i].trimmingCharacters(in: .whitespaces)
                    guard let itemText = parseBulletItem(bt) else { break }
                    items.append(itemText)
                    i += 1
                }
                blocks.append(.bulletList(items))
                continue
            }

            // 7. Numbered List (1. / 2. / 1）)
            if parseNumberedItem(trimmed) != nil {
                var items: [(number: String, text: String)] = []
                while i < lines.count {
                    let nt = lines[i].trimmingCharacters(in: .whitespaces)
                    guard let parsed = parseNumberedItem(nt) else { break }
                    items.append(parsed)
                    i += 1
                }
                blocks.append(.numberedList(items))
                continue
            }

            // 8. Paragraph (collect consecutive non-block lines)
            var paraLines: [String] = []
            while i < lines.count {
                let pt = lines[i].trimmingCharacters(in: .whitespaces)
                if pt.isEmpty ||
                    pt.hasPrefix("```") ||
                    isHorizontalRule(pt) ||
                    parseHeading(pt) != nil ||
                    pt.hasPrefix(">") ||
                    parseBulletItem(pt) != nil ||
                    parseNumberedItem(pt) != nil ||
                    (pt.contains("|") && i + 1 < lines.count && isTableSeparator(lines[i + 1])) {
                    break
                }
                paraLines.append(lines[i])
                i += 1
            }
            if !paraLines.isEmpty {
                blocks.append(.paragraph(paraLines.joined(separator: "\n")))
            }
        }

        return blocks
    }

    private static func isHorizontalRule(_ s: String) -> Bool {
        let stripped = s.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3 else { return false }
        return stripped.allSatisfy { $0 == "-" } || stripped.allSatisfy { $0 == "*" } || stripped.allSatisfy { $0 == "_" }
    }

    private static func parseHeading(_ s: String) -> (Int, String)? {
        var count = 0
        for ch in s {
            if ch == "#" { count += 1 } else { break }
        }
        guard count >= 1 && count <= 6 else { return nil }
        let rest = s.dropFirst(count)
        guard rest.first == " " || rest.first == "\t" else { return nil }
        return (count, rest.trimmingCharacters(in: .whitespaces))
    }

    private static func parseBulletItem(_ s: String) -> String? {
        for prefix in ["- ", "* ", "+ ", "• "] {
            if s.hasPrefix(prefix) {
                return String(s.dropFirst(prefix.count))
            }
        }
        return nil
    }

    private static func parseNumberedItem(_ s: String) -> (number: String, text: String)? {
        var digits = ""
        for ch in s {
            if ch.isNumber { digits.append(ch) } else { break }
        }
        guard !digits.isEmpty else { return nil }
        let rest = s.dropFirst(digits.count)
        if rest.hasPrefix(". ") {
            return (digits, String(rest.dropFirst(2)))
        }
        if rest.hasPrefix("、") {
            return (digits, String(rest.dropFirst(1)).trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        guard t.contains("|") && t.contains("-") else { return false }
        let allowed = CharacterSet(charactersIn: "|-: \t")
        return t.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") { s.removeFirst() }
        if s.hasSuffix("|") { s.removeLast() }
        return s.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func parseTableAlignments(_ separatorLine: String) -> [Alignment] {
        splitTableRow(separatorLine).map { cell in
            let t = cell.trimmingCharacters(in: .whitespaces)
            let left = t.hasPrefix(":")
            let right = t.hasSuffix(":")
            if left && right { return .center }
            if right { return .trailing }
            return .leading
        }
    }
}
