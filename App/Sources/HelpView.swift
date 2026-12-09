// MacTermX — a native serial terminal for macOS.
// Copyright (C) 2026 Jensy Leonardo Martínez Cruz
//
// This program is free software under the GNU General Public License v3.0
// or later. It comes with ABSOLUTELY NO WARRANTY. See the LICENSE file.

import SwiftUI

/// "MacTermX Help" window: searchable sidebar of topics, detail page per topic.
struct HelpView: View {
    @State private var topics: [HelpTopic] = HelpLibrary.topics
    @State private var selection: HelpTopic.ID? = HelpLibrary.topics.first?.id
    @State private var query = ""

    private var matches: [HelpTopic] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return topics }
        return topics.filter { topic in
            if topic.title.lowercased().contains(needle) { return true }
            return topic.sections.contains { section in
                (section.heading?.lowercased().contains(needle) ?? false)
                    || section.paragraphs.contains { $0.lowercased().contains(needle) }
                    || section.rows.contains {
                        $0.term.lowercased().contains(needle) || $0.detail.lowercased().contains(needle)
                    }
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(matches) { topic in
                    Label(topic.title, systemImage: topic.symbol).tag(topic.id)
                }
            }
            .searchable(text: $query, placement: .sidebar, prompt: "Search help")
            .navigationSplitViewColumnWidth(min: 220, ideal: 240)
            .overlay {
                if matches.isEmpty {
                    EmptyStateView(
                        title: "No Results",
                        systemImage: "magnifyingglass",
                        message: "Nothing in the help matches “\(query)”."
                    )
                }
            }
        } detail: {
            if let topic = topics.first(where: { $0.id == selection }) {
                TopicPage(topic: topic)
            } else {
                EmptyStateView(title: "Pick a Topic", systemImage: "book", message: "Choose a topic on the left.")
            }
        }
        .frame(minWidth: 820, minHeight: 560)
    }
}

private struct TopicPage: View {
    let topic: HelpTopic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(topic.title)
                    .font(.largeTitle.bold())
                ForEach(topic.sections) { section in
                    SectionView(section: section)
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct SectionView: View {
    let section: HelpSection

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let heading = section.heading {
                Text(heading)
                    .font(.title3.bold())
            }
            ForEach(section.paragraphs, id: \.self) { paragraph in
                Text(.init(paragraph))
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(section.rows) { row in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(row.term)
                            .font(.body.bold())
                        if let note = row.note {
                            Text(note)
                                .font(.caption)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                    Text(row.detail)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 4)
            }
        }
    }
}
