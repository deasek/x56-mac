import AppKit

/// The system's own About window, with who made the program and where its code is.
enum About {
    static let author = "deasek"
    static let authorPage = URL(string: "https://github.com/deasek")!
    static let repository = URL(string: "https://github.com/deasek/x56-mac")!

    static func show() {
        var options: [NSApplication.AboutPanelOptionKey: Any] = [.credits: credits]
        // The system may still remember the icon of an earlier build.
        options[.applicationIcon] = Bundle.main.url(forResource: "X56", withExtension: "icns").flatMap(NSImage.init(contentsOf:))
        NSApp.orderFrontStandardAboutPanel(options: options)
    }

    private static var credits: NSAttributedString {
        let centred = NSMutableParagraphStyle()
        (centred.alignment, centred.paragraphSpacing) = (.center, 4)
        let plain: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.labelColor, .paragraphStyle: centred]
        let text = NSMutableAttributedString(string: "Made by ", attributes: plain)
        text.append(NSAttributedString(string: author, attributes: plain.merging([.link: authorPage]) { $1 }))
        text.append(NSAttributedString(string: "\n", attributes: plain))
        text.append(NSAttributedString(string: "github.com/deasek/x56-mac", attributes: plain.merging([.link: repository]) { $1 }))
        return text
    }
}
