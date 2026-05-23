import Foundation
import SwiftUI
import WatchKit

struct DailyWordsView: View {
    @StateObject private var store = DailyWordStore()
    @State private var confettiTrigger = 0

    var body: some View {
        ZStack {
            AnimatedBackdrop(progress: store.progress)

            ScrollView {
                VStack(spacing: 8) {
                    DailyHeader(
                        rememberedCount: store.rememberedCount,
                        totalCount: store.words.count,
                        progress: store.progress
                    )

                    if store.visibleWords.isEmpty {
                        CompletionPanel(
                            completed: store.rememberedCount == store.words.count,
                            onReset: {
                                playHaptic(.click)
                                withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) {
                                    store.restoreToday()
                                }
                            }
                        )
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                    } else {
                        ForEach(store.visibleWords) { word in
                            WordCard(
                                word: word,
                                isRemembered: store.rememberedIDs.contains(word.id),
                                onRemember: { remember(word) },
                                onRemove: { remove(word) }
                            )
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.88).combined(with: .opacity),
                                removal: .move(edge: .trailing).combined(with: .opacity)
                            ))
                        }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 7)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
            .scrollTargetBehavior(.viewAligned)

            ConfettiBurst(trigger: confettiTrigger)
        }
        .task {
            await store.refreshVocabulary()
        }
    }

    private func remember(_ word: VocabWord) {
        let willRemember = !store.rememberedIDs.contains(word.id)

        withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
            store.toggleRemembered(word)
        }

        if willRemember {
            confettiTrigger += 1
            playHaptic(.success)
        } else {
            playHaptic(.click)
        }
    }

    private func remove(_ word: VocabWord) {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
            store.remove(word)
        }
        playHaptic(.directionDown)
    }

    private func playHaptic(_ type: WKHapticType) {
        WKInterfaceDevice.current().play(type)
    }
}

private struct DailyHeader: View {
    let rememberedCount: Int
    let totalCount: Int
    let progress: Double

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Daily 5")
                    .font(.headline.weight(.heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text(VocabularyBank.dayKey())
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            ZStack {
                Circle()
                    .stroke(.white.opacity(0.18), lineWidth: 5)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        AngularGradient(
                            colors: [.mint, .cyan, .pink, .orange, .mint],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                Text("\(rememberedCount)/\(max(totalCount, 1))")
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 42, height: 42)
            .accessibilityLabel("\(rememberedCount) of \(totalCount) words remembered")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct WordCard: View {
    let word: VocabWord
    let isRemembered: Bool
    let onRemember: () -> Void
    let onRemove: () -> Void

    @State private var gleam = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(word.term)
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.48)

                    HStack(spacing: 5) {
                        Text(word.partOfSpeech.uppercased())
                            .font(.system(size: 8, weight: .bold, design: .rounded))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(.white.opacity(0.18), in: Capsule())

                        Text(word.pronunciation)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.78))
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                    }
                }

                Spacer(minLength: 4)

                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white.opacity(0.78))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(word.term)")
            }

            Text(word.meaning)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if !word.example.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(word.example)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.74))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button(action: onRemember) {
                Label(isRemembered ? "Remembered" : "Got it", systemImage: isRemembered ? "checkmark.circle.fill" : "sparkles")
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .tint(isRemembered ? .green : .white.opacity(0.24))
        }
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
        .padding(10)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .topLeading) {
            if isRemembered {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 20, weight: .black))
                    .foregroundStyle(.white, .green)
                    .padding(8)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(.white.opacity(isRemembered ? 0.42 : 0.14), lineWidth: isRemembered ? 2 : 1)
        }
        .scaleEffect(isRemembered ? 0.97 : 1)
        .rotation3DEffect(.degrees(isRemembered ? -2 : 0), axis: (x: 0.0, y: 1.0, z: 0.0))
        .shadow(color: word.primaryColor.opacity(isRemembered ? 0.45 : 0.25), radius: isRemembered ? 10 : 6, y: 4)
        .highPriorityGesture(TapGesture(count: 2).onEnded(onRemove))
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                gleam.toggle()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(word.term), \(word.meaning)")
    }

    private var cardBackground: some View {
        LinearGradient(colors: word.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                LinearGradient(
                    colors: [
                        .white.opacity(gleam ? 0.24 : 0.05),
                        .clear,
                        .black.opacity(0.20)
                    ],
                    startPoint: gleam ? .topLeading : .bottomLeading,
                    endPoint: gleam ? .bottomTrailing : .topTrailing
                )
            }
    }
}

private struct CompletionPanel: View {
    let completed: Bool
    let onReset: () -> Void

    var body: some View {
        VStack(spacing: 9) {
            Image(systemName: completed ? "checkmark.seal.fill" : "moon.stars.fill")
                .font(.system(size: 34, weight: .heavy))
                .foregroundStyle(completed ? .green : .mint)
                .symbolRenderingMode(.hierarchical)

            Text(completed ? "All Remembered" : "Deck Cleared")
                .font(.headline.weight(.heavy))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)

            Text("Fresh words arrive tomorrow.")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)

            Button("Reset") {
                onReset()
            }
            .font(.caption.weight(.bold))
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct AnimatedBackdrop: View {
    let progress: Double

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let phase = (sin(time / 2.4) + 1) / 2

            LinearGradient(
                colors: [
                    Color(red: 0.05 + phase * 0.05, green: 0.10, blue: 0.18 + progress * 0.10),
                    Color(red: 0.04, green: 0.22 + progress * 0.16, blue: 0.20),
                    Color(red: 0.34 + phase * 0.12, green: 0.12, blue: 0.22)
                ],
                startPoint: phase > 0.5 ? .topLeading : .bottomLeading,
                endPoint: .bottomTrailing
            )
            .overlay(.black.opacity(0.16))
            .ignoresSafeArea()
        }
    }
}

private struct ConfettiBurst: View {
    let trigger: Int
    @State private var animate = false

    private let colors: [Color] = [.mint, .pink, .yellow, .cyan, .orange, .green]

    var body: some View {
        ZStack {
            if trigger > 0 {
                ForEach(0..<22, id: \.self) { index in
                    let angle = (Double(index) / 22.0) * Double.pi * 2
                    let distance = 28 + CGFloat(index % 5) * 9

                    Capsule()
                        .fill(colors[index % colors.count])
                        .frame(width: 3, height: 9)
                        .rotationEffect(.degrees(Double(index * 31)))
                        .offset(
                            x: animate ? CGFloat(cos(angle)) * distance : 0,
                            y: animate ? CGFloat(sin(angle)) * distance : 0
                        )
                        .opacity(animate ? 0 : 1)
                        .scaleEffect(animate ? 0.25 : 1)
                }
            }
        }
        .frame(width: 1, height: 1)
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in
            animate = false
            DispatchQueue.main.async {
                withAnimation(.easeOut(duration: 0.85)) {
                    animate = true
                }
            }
        }
    }
}

private extension VocabWord {
    var colors: [Color] {
        switch palette {
        case "coral":
            return [Color(red: 0.96, green: 0.32, blue: 0.34), Color(red: 0.55, green: 0.16, blue: 0.38)]
        case "mint":
            return [Color(red: 0.00, green: 0.70, blue: 0.52), Color(red: 0.05, green: 0.34, blue: 0.47)]
        case "blue":
            return [Color(red: 0.13, green: 0.45, blue: 0.95), Color(red: 0.17, green: 0.17, blue: 0.52)]
        case "gold":
            return [Color(red: 0.98, green: 0.62, blue: 0.18), Color(red: 0.62, green: 0.21, blue: 0.12)]
        case "plum":
            return [Color(red: 0.62, green: 0.24, blue: 0.86), Color(red: 0.28, green: 0.18, blue: 0.48)]
        default:
            return [Color(red: 0.00, green: 0.58, blue: 0.72), Color(red: 0.03, green: 0.25, blue: 0.35)]
        }
    }

    var primaryColor: Color {
        colors.first ?? .mint
    }
}

struct DailyWordsView_Previews: PreviewProvider {
    static var previews: some View {
        DailyWordsView()
    }
}
