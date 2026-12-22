//
//  PhraseListView.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import SwiftUI

struct PhraseListView: View {
    let title: String
    let lessons: [Lesson]
    let allLessons: [Lesson]


    var body: some View {
        List {
            ForEach(Array(lessons.enumerated()), id: \.element.id) { idx, lesson in
                NavigationLink {
                    PhraseLearnView(
                        lesson: lesson,
                        impostorLessons: lessons.filter { $0.id != lesson.id }
                    )
                } label: {
                    HStack(spacing: 12) {
                        Text("\(idx + 1).")
                            .foregroundStyle(.secondary)
                            .frame(width: 26, alignment: .leading)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(lesson.igbo).font(.headline)
                            Text(lesson.english)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                        Image(systemName: "arrow.right.circle.fill")
                            .foregroundStyle(.blue)
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(title)
    }
}
