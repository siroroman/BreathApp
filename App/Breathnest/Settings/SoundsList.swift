import BreathnestKit
import SwiftUI

/// The single-choice list of the five sounds (design screen 7), shared by the detail sheet and the Session menu.
/// The chosen row is `ring` with a check mark, the others `fg`. The Session plays the chosen one: a tone at each
/// inhale, a lower
/// one at each exhale and ticks in a hold (#210).
struct SoundsList: View {
    let chosen: SoundID
    let scale: DesignScale
    let onChoose: (SoundID) -> Void

    var body: some View {
        rows
            .scrolls(if: scale.isAccessibility)
            .background(Color(.pop))
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(SoundID.allCases, id: \.self) { sound in
                let isChosen = sound == chosen
                Button {
                    onChoose(sound)
                } label: {
                    HStack {
                        Text(verbatim: ExerciseText.soundName(sound))
                            .designFont(.body, 17, weight: .medium)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if isChosen {
                            Image(systemName: "checkmark")
                                .font(.system(size: 20, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(Color(isChosen ? .ring : .fg))
                    .padding(.horizontal, 16)
                    .frame(minHeight: scale(48, 92))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
                .accessibilityIdentifier("sounds.option.\(sound.rawValue)")
            }
        }
    }
}

extension View {
    /// At the accessibility sizes wrapped words can make a popover taller than the room for it, so it scrolls.
    @ViewBuilder func scrolls(if isScrolling: Bool) -> some View {
        if isScrolling {
            ScrollView { self }.scrollBounceBehavior(.basedOnSize)
        } else {
            self
        }
    }
}
