import AgentDeckKit
import SwiftUI

/// Help topics. Every page of the app has one, opened by the "?" button.
enum GuideTopic: String, CaseIterable, Identifiable {
    case start, concepts, kinds, agentsExample, overview, projects, projectPage, global, library, item, copy, importing
    case creating, marketplace, skillsCLI, memory, tools, reset, reads, backup, appearance, menuBar, shortcuts, faq

    var id: String { rawValue }
}

enum GuideBlock {
    case heading(String)
    case paragraph(String)
    case steps([String])
    case bullets([String])
    case tip(String)
    case warning(String)
    case table([(String, String)])
    case code(String)
}

struct GuideSection {
    var title: String
    var symbol: String
    var color: Color
    var intro: String
    var blocks: [GuideBlock]

    /// Full text, for search.
    var searchableText: String {
        ([title, intro] + blocks.flatMap { block -> [String] in
            switch block {
            case .heading(let s), .paragraph(let s), .tip(let s), .warning(let s), .code(let s): [s]
            case .steps(let list), .bullets(let list): list
            case .table(let rows): rows.flatMap { [$0.0, $0.1] }
            }
        }).joined(separator: " ")
    }
}

extension GuideTopic {
    /// Section in the current interface language.
    var section: GuideSection {
        Localization.language == .italian ? italianSection : englishSection
    }
}
