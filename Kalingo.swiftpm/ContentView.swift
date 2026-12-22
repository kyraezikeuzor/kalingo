//
//  ContentView.swift
//  kalingo
//
//  Created by Kyra Ezikeuzor on 2/28/26.
//

import SwiftUI

struct ContentView: View {
    @StateObject private var store = LessonStore()
    @AppStorage("onboardingStep") private var onboardingStep: Int = 0
    @AppStorage("selectedLanguageCode") private var selectedLanguageCode: String = "ig"

    var body: some View {
        NavigationStack {
            Group {
                switch onboardingStep {
                case 0:
                    WelcomeStep { onboardingStep = 1 }
                case 1:
                    LanguageStep(
                        selectedLanguageCode: $selectedLanguageCode,
                        onContinue: { onboardingStep = 2 }
                    )
                default:
                    CategoryListView(store: store)
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        .onAppear { store.load() }
    }
}

private struct WelcomeStep: View {
    let onStart: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Text("Start Kalingo")
                .font(.largeTitle.bold())
            Text("AI language learning app for African languages!")
                .font(.title3)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 24)
            Spacer()
            Button("Continue", action: onStart)
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
        }
    }
}

private struct LanguageStep: View {
    @Binding var selectedLanguageCode: String
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("What would you like to learn?")
                .font(.title2.bold())
                .padding(.top, 12)

            Button {
                selectedLanguageCode = "ig"
            } label: {
                HStack {
                    Text("Igbo").font(.headline)
                    Spacer()
                    if selectedLanguageCode == "ig" {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.blue)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.gray.opacity(0.35), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            Spacer()

            Button("Continue", action: onContinue)
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 20)
        }
        .padding(.horizontal, 16)
    }
}
