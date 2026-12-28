//
//  CodeEditorView.swift
//  Unix C Playground
//
//  A UITextView tuned for C with a synchronized line-number gutter and syntax colors.
//

import SwiftUI
import UIKit

struct CodeEditorView: UIViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> UIView {
        let editor = CodeEditorContainer()
        editor.textView.delegate = context.coordinator
        context.coordinator.gutter = editor.gutter
        editor.textView.text = text
        context.coordinator.applySyntaxHighlighting(to: editor.textView)
        return editor
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let editor = uiView as? CodeEditorContainer,
              editor.textView.text != text else { return }

        editor.textView.text = text
        editor.textView.selectedRange = NSRange(location: 0, length: 0)
        editor.textView.setContentOffset(.zero, animated: false)
        context.coordinator.applySyntaxHighlighting(to: editor.textView)
        editor.gutter.setNeedsDisplay()
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        private var text: Binding<String>
        fileprivate weak var gutter: LineNumberGutter?

        init(text: Binding<String>) {
            self.text = text
        }

        func textViewDidChange(_ textView: UITextView) {
            if text.wrappedValue != textView.text {
                text.wrappedValue = textView.text
            }
            applySyntaxHighlighting(to: textView)
            gutter?.setNeedsDisplay()
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            gutter?.setNeedsDisplay()
        }

        func applySyntaxHighlighting(to textView: UITextView) {
            let source = textView.text ?? ""
            let storage = textView.textStorage
            let selection = textView.selectedRange
            let contentOffset = textView.contentOffset
            let font = UIFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
            let baseColor = UIColor(LCARSColors.code)
            let range = NSRange(location: 0, length: (source as NSString).length)

            storage.beginEditing()
            if range.length > 0 {
                storage.setAttributes([.font: font, .foregroundColor: baseColor], range: range)
                Self.applyColors(to: storage, source: source)
            }
            storage.endEditing()

            textView.font = font
            textView.textColor = baseColor
            textView.typingAttributes = [.font: font, .foregroundColor: baseColor]
            textView.selectedRange = NSRange(location: min(selection.location, range.length),
                                             length: min(selection.length, max(0, range.length - selection.location)))
            textView.setContentOffset(contentOffset, animated: false)
        }

        private static func applyColors(to storage: NSTextStorage, source: String) {
            let pattern = "//[^\\n]*|/\\*[\\s\\S]*?(?:\\*/|$)|\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'|\\b[A-Za-z_][A-Za-z0-9_]*\\b"
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
            let nsSource = source as NSString
            let fullRange = NSRange(location: 0, length: nsSource.length)
            let keywords: Set<String> = [
                "auto", "break", "case", "const", "continue", "default", "do", "else",
                "extern", "for", "goto", "if", "register", "return", "sizeof", "static",
                "switch", "typedef", "volatile", "while", "struct", "union", "enum"
            ]
            let types: Set<String> = [
                "_Bool", "bool", "char", "double", "FILE", "float", "int", "long",
                "short", "signed", "size_t", "ssize_t", "unsigned", "void"
            ]

            regex.enumerateMatches(in: source, range: fullRange) { match, _, _ in
                guard let range = match?.range, range.length > 0 else { return }
                let token = nsSource.substring(with: range)
                let color: UIColor

                if token.hasPrefix("//") || token.hasPrefix("/*") {
                    color = UIColor(LCARSColors.lavender)
                } else if token.hasPrefix("\"") {
                    color = UIColor(LCARSColors.green)
                } else if token.hasPrefix("'") {
                    color = UIColor(LCARSColors.peach)
                } else if types.contains(token) {
                    color = UIColor(LCARSColors.cyan)
                } else if keywords.contains(token) {
                    color = UIColor(LCARSColors.orange)
                } else {
                    return
                }

                storage.addAttribute(.foregroundColor, value: color, range: range)
            }
        }
    }
}

private final class CodeEditorContainer: UIView {
    let gutter = LineNumberGutter()
    let textView = UITextView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        gutter.translatesAutoresizingMaskIntoConstraints = false
        textView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(gutter)
        addSubview(textView)

        NSLayoutConstraint.activate([
            gutter.leadingAnchor.constraint(equalTo: leadingAnchor),
            gutter.topAnchor.constraint(equalTo: topAnchor),
            gutter.bottomAnchor.constraint(equalTo: bottomAnchor),
            gutter.widthAnchor.constraint(equalToConstant: 38),
            textView.leadingAnchor.constraint(equalTo: gutter.trailingAnchor),
            textView.trailingAnchor.constraint(equalTo: trailingAnchor),
            textView.topAnchor.constraint(equalTo: topAnchor),
            textView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        textView.backgroundColor = .clear
        textView.tintColor = UIColor(LCARSColors.orange)
        textView.font = UIFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.spellCheckingType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.keyboardType = .asciiCapable
        textView.keyboardDismissMode = .interactive
        textView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 14, right: 8)
        textView.alwaysBounceVertical = true
        textView.delegate = nil
        gutter.textView = textView
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

fileprivate final class LineNumberGutter: UIView {
    weak var textView: UITextView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(LCARSColors.consoleBackground)
        isUserInteractionEnabled = false
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard let textView else { return }

        let font = UIFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor(LCARSColors.dim),
            .paragraphStyle: paragraph
        ]
        let source = textView.text as NSString
        var lineStart = 0
        var lineNumber = 1

        while lineStart <= source.length {
            if let position = textView.position(from: textView.beginningOfDocument, offset: lineStart) {
                let caret = textView.caretRect(for: position)
                if caret.maxY >= rect.minY && caret.minY <= rect.maxY {
                    let lineRect = CGRect(x: 0,
                                          y: caret.minY + (caret.height - font.lineHeight) / 2,
                                          width: bounds.width - 8,
                                          height: font.lineHeight)
                    (String(lineNumber) as NSString).draw(in: lineRect, withAttributes: attributes)
                }
            }

            guard lineStart < source.length else { break }
            let nextStart = NSMaxRange(source.lineRange(for: NSRange(location: lineStart, length: 0)))
            guard nextStart > lineStart else { break }
            lineStart = nextStart
            lineNumber += 1
        }

        if let context = UIGraphicsGetCurrentContext() {
            context.setStrokeColor(UIColor(LCARSColors.orange.opacity(0.22)).cgColor)
            context.setLineWidth(1 / UIScreen.main.scale)
            context.move(to: CGPoint(x: bounds.maxX - 0.5, y: rect.minY))
            context.addLine(to: CGPoint(x: bounds.maxX - 0.5, y: rect.maxY))
            context.strokePath()
        }
    }
}

