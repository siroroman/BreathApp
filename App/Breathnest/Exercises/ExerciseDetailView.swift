import BreathnestKit
import SwiftUI

/// Screen 6 of the design: the Exercise detail bottom sheet.
struct ExerciseDetailView: View {
    @State private var viewModel: ExerciseDetailViewModel
    @State private var session: SessionViewModel?
    @State private var isSoundsOpen = false
    @State private var isPickerOpen = false
    @State private var isEditing = false
    @State private var isConfirmingDelete = false
    private let dependencies: AppDependencies
    private let savedCustom: CustomExerciseRecord?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale

    init(exercise: Exercise, custom: CustomExerciseRecord? = nil, dependencies: AppDependencies) {
        self.dependencies = dependencies
        savedCustom = custom
        _viewModel = State(initialValue: ExerciseDetailViewModel(
            exercise: exercise, settings: dependencies.settings, lastSession: dependencies.lastSession
        ))
    }

    /// The saved record, read live so an edit made from this sheet shows at once.
    private var custom: CustomExerciseRecord? {
        savedCustom.flatMap { dependencies.customExercises.record(withID: $0.id) }
    }

    var body: some View {
        let scale = DesignScale(typeSize: typeSize)
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: scale(22, 30)) {
                    Capsule()
                        .fill(Color(.outline))
                        .frame(width: 36, height: 5)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                    cancelButton
                    header
                    durationSection(scale: scale)
                    settingsGroup(scale: scale)
                    Spacer(minLength: 0)
                    startButton(scale: scale)
                    if let custom { deleteButton(custom, scale: scale) }
                }
                .padding(.top, 10)
                .padding(.horizontal, 20)
                .padding(.bottom, 36)
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(Color(.fg))
        .background(Color(.bg))
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(38)
        .presentationBackground(Color(.bg))
        .sheet(isPresented: $isEditing) {
            if let custom {
                NewExerciseView(editing: custom) { edited in
                    dependencies.customExercises.update(edited)
                    viewModel.update(exercise: edited.exercise)
                }
            }
        }
        .confirmationDialog(
            Text("detail.delete.confirm.title \(custom?.name ?? "")"), isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("detail.delete", role: .destructive) {
                if let custom {
                    dependencies.customExercises.delete(id: custom.id)
                    Task { await dependencies.reminders.start() }
                }
                dismiss()
            }
        } message: {
            Text("detail.delete.confirm.message")
        }
        // Closing the cover leaves the sheet as it was, with the same Duration and Haptics choice.
        .fullScreenCover(item: $session) { session in
            SessionView(viewModel: session, dependencies: dependencies, custom: custom) { self.session = nil }
        }
    }

    /// Cancel on the left; a custom Exercise also has Edit on the right (built-in Exercises have none).
    private var cancelButton: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Text("common.cancel")
                    .designFont(.body, 17, weight: .medium)
                    .foregroundStyle(Color(.ring))
                    .frame(minHeight: 44, alignment: .leading)
            }
            .accessibilityIdentifier("detail.cancelButton")
            Spacer(minLength: 8)
            if let custom {
                Button {
                    isEditing = true
                } label: {
                    Text("detail.edit")
                        .designFont(.body, 17, weight: .medium)
                        .foregroundStyle(Color(.ring))
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(ExerciseText.editLabel(name: custom.name))
                .accessibilityIdentifier("detail.editButton")
            }
        }
    }

    /// A plain destructive text button under Start, so it is never next to the main action.
    private func deleteButton(_ custom: CustomExerciseRecord, scale: DesignScale) -> some View {
        Button(role: .destructive) {
            isConfirmingDelete = true
        } label: {
            Text("detail.delete")
                .designFont(.body, 17, weight: .medium)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, minHeight: scale(44, 76))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ExerciseText.deleteLabel(name: custom.name))
        .accessibilityIdentifier("detail.deleteButton")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: ExerciseText.name(of: viewModel.exercise, custom: custom))
                .designFont(.title, 30, weight: .bold, tracking: -0.02, lineHeight: 1.15)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("detail.title")
            Text(verbatim: ExerciseText.patternWithNames(viewModel.exercise.pattern, locale: locale))
                .designFont(.callout, 16, lineHeight: 1.35)
                .foregroundStyle(Color(.fg2))
                .padding(.top, 6)
                .accessibilityIdentifier("detail.pattern")
            Text(verbatim: ExerciseText.description(of: viewModel.exercise, custom: custom))
                .designFont(.subheadline, 15, lineHeight: 1.4)
                .foregroundStyle(Color(.fg2))
                .padding(.top, 10)
                .accessibilityIdentifier("detail.description")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One bordered row: the label, a minus button, the chosen length as a button and a plus button. Tapping the
    /// length opens the wheel picker under the row (screen 6, #205, #222); the value is `ring`.
    private func durationSection(scale: DesignScale) -> some View {
        let value = ExerciseText.option(viewModel.selectedDuration, wholeMinutes: true)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("detail.duration")
                    .designFont(.subheadline, 15, weight: .semibold, lineHeight: 1.3)
                    .foregroundStyle(Color(.fg2))
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                stepButton(systemName: "minus", enabled: viewModel.canDecrement, scale: scale) {
                    viewModel.decrement()
                }
                .accessibilityLabel(Text("detail.duration.decrease"))
                .accessibilityIdentifier("detail.durationDecrease")
                durationValueButton(value: value, scale: scale)
                stepButton(systemName: "plus", enabled: viewModel.canIncrement, scale: scale) {
                    viewModel.increment()
                }
                .accessibilityLabel(Text("detail.duration.increase"))
                .accessibilityIdentifier("detail.durationIncrease")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: scale(64, 108))
            .background(Color(.surface))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color(.ring), lineWidth: 1.5))

            if isPickerOpen {
                durationPicker
            }
        }
    }

    private func durationValueButton(value: String, scale: DesignScale) -> some View {
        Button {
            withAnimation(.snappy) { isPickerOpen.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(verbatim: value)
                    .designFont(.title2, 24, weight: .bold)
                    .monospacedDigit()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Color(.ring))
            .frame(minWidth: 44, minHeight: scale(44, 76))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("detail.duration"))
        .accessibilityValue(ExerciseText.spokenLength(viewModel.selectedDuration, locale: locale))
        .accessibilityHint(Text("detail.duration.hint"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("detail.durationValue")
    }

    private func stepButton(
        systemName: String, enabled: Bool, scale: DesignScale, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color(.fg))
                .frame(width: scale(44, 76), height: scale(44, 76))
                .background(Circle().fill(Color(.track)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }

    /// A native wheel over 1 to 30 minutes, the same for every Exercise.
    private var durationPicker: some View {
        Picker(
            selection: Binding(get: { viewModel.selectedMinutes }, set: { viewModel.select(minutes: $0) })
        ) {
            ForEach(viewModel.pickerMinutes, id: \.self) { minutes in
                Text(verbatim: ExerciseText.option(.seconds(minutes * 60), wholeMinutes: true))
                    .monospacedDigit()
                    .tag(minutes)
            }
        } label: {
            Text("detail.duration")
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .accessibilityIdentifier("detail.durationPicker")
        .transition(.opacity)
    }

    /// Sounds, Sound and Haptics: one group of three rows (design screen 6).
    private func settingsGroup(scale: DesignScale) -> some View {
        VStack(spacing: 0) {
            soundsRow(scale: scale)
            switchRow(
                "detail.sound", id: "detail.soundToggle", scale: scale,
                isOn: Binding(get: { viewModel.isSoundOn }, set: { viewModel.setSound(isOn: $0) })
            )
            switchRow(
                "detail.haptics", id: "detail.hapticsToggle", scale: scale,
                isOn: Binding(get: { viewModel.isHapticsOn }, set: { viewModel.setHaptics(isOn: $0) })
            )
        }
        .background(Color(.surface))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func soundsRow(scale: DesignScale) -> some View {
        let tint = Color(isSoundsOpen ? .ring : .fg)
        return Button {
            isSoundsOpen = true
        } label: {
            HStack(spacing: 8) {
                Text("detail.sounds")
                    .designFont(.body, 17, weight: .medium)
                Spacer(minLength: 8)
                Text(verbatim: ExerciseText.soundName(viewModel.soundID))
                    .designFont(.body, 17, weight: .medium)
                    .foregroundStyle(Color(isSoundsOpen ? .ring : .fg2))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(isSoundsOpen ? .ring : .fg2))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 16)
            .padding(.vertical, scale(10, 18))
            .frame(minHeight: scale(44, 88))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("detail.sounds"))
        .accessibilityValue(ExerciseText.soundName(viewModel.soundID))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("detail.soundsRow")
        .popover(isPresented: $isSoundsOpen, arrowEdge: .top) {
            SoundsList(chosen: viewModel.soundID, scale: scale) { sound in
                viewModel.select(sound: sound)
                isSoundsOpen = false
            }
            .frame(width: scale.isAccessibility ? nil : 260)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Color(.line), lineWidth: 1))
            .presentationCompactAdaptation(.popover)
            .presentationBackground(Color(.pop))
        }
    }

    private func switchRow(
        _ title: LocalizedStringKey, id: String, scale: DesignScale, isOn: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .designFont(.body, 17, weight: .medium)
        }
        .tint(Color(.ring))
        .padding(.horizontal, 16)
        .padding(.vertical, scale(10, 18))
        .frame(minHeight: scale(44, 88))
        .accessibilityIdentifier(id)
    }

    private func startButton(scale: DesignScale) -> some View {
        Button {
            viewModel.sessionStarted()
            session = dependencies.makeSession(exercise: viewModel.exercise, requested: viewModel.selectedDuration)
        } label: {
            Text("detail.start")
                .designFont(.title3, 19, weight: .semibold)
                .foregroundStyle(Color(.bg))
                .frame(maxWidth: .infinity, minHeight: scale(54, 96))
                .background(Capsule().fill(Color(.fg)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("detail.startButton")
    }
}
