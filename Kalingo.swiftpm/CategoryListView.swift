//
//  CategoryListView.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import SwiftUI

struct CategoryListView: View {
    @ObservedObject var store: LessonStore

    private func emoji(for name: String) -> String {
        switch name {
        case "Everyday Conversations":
            return "💬"
        case "Family":
            return "👨‍👩‍👧‍👦"
        case "Greetings":
            return "👋"
        case "Parents":
            return "🧑‍🍼"
        case "School":
            return "🏫"
        case "Traveling Back Home":
            return "🏠"
        case "Work":
            return "💼"
        case "Parties":
            return "🎉"
        default:
            return "📚"
        }
    }

    private var borderStrokeColor: Color { Color.gray.opacity(0.25) }

    var body: some View {
        ScrollView {
            if store.categories.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.yellow)
                    Text("No lessons found")
                        .font(.headline)
                    Text("Make sure Resources/Igbo/offline_lessons.json and audio files are included in the app bundle.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 40)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text("Choose a Category")
                    .font(.title2.bold())
                    .padding(.bottom, 4)

                ForEach(store.categories) { category in
                    NavigationLink {
                        PhraseListView(
                            title: category.name,
                            lessons: store.lessons(in: category.slug),
                            allLessons: store.lessons
                        )
                    } label: {
                        HStack {
                            Text(emoji(for: category.name))
                                .font(.title3)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(category.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("\(category.count) phrases")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(.blue)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 66)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(
                                    borderStrokeColor,
                                    lineWidth: 1
                                )
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .navigationTitle("Kalingo")
    }
}

