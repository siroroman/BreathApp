import BreathnestKit
import SwiftUI

/// Screen 12 of the design: the New reminder sheet. Time on the system wheel, the Exercise in a menu, the Repeat days
/// and the Add reminder button. `add` returns `false` when nothing was saved (the permission is denied), and the
/// sheet then closes so the Reminder screen can explain it.
struct NewReminderView: View {
    let dependencies: AppDependencies
    let add: (_ time: (hour: Int, minute: Int), _ exerciseID: String, _ weekdays: Set<Int>) async -> Bool
    /// Only when editing: deletes the saved Reminder. The sheet asks first.
    private let delete: (() async -> Void)?
    private let editing: Reminder?

    @State private var viewModel: NewReminderViewModel
    @State private var isConfirmingDelete = false
    /// True from the first tap on Add reminder, so a second tap cannot save another Reminder.
    @State private var isSaving = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `editing` fills the sheet with a saved Reminder: the title reads Edit reminder, the button Save, and `add`
    /// then saves the changes to that Reminder.
    init(
        dependencies: AppDependencies, editing: Reminder? = nil,
        add: @escaping (_ time: (hour: Int, minute: Int), _ exerciseID: String, _ weekdays: Set<Int>) async -> Bool,
        delete: (() async -> Void)? = nil
    ) {
        self.dependencies = dependencies
        self.add = add
        self.editing = editing
        self.delete = editing == nil ? nil : delete
        _viewModel = State(initialValue: editing.map { NewReminderViewModel(editing: $0) } ?? NewReminderViewModel())
    }

    private var exercises: [Exercise] {
        dependencies.customExercises.exercises + Exercise.builtIn
    }

    var body: some View {
        let scale = DesignScale(typeSize: typeSize)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Button { dismiss() } label: {
                    Text("common.cancel")
                        .designFont(.body, 17, weight: .medium)
                        .foregroundStyle(Color(.ring))
                        .frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("newReminder.cancelButton")
                Text(editing == nil ? "newReminder.title" : "editReminder.title")
                    .designFont(.title, 30, weight: .bold, tracking: -0.02, lineHeight: 1.15)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("newReminder.title")
                timeSection(scale: scale)
                exerciseRow(scale: scale)
                repeatSection(scale: scale)
                Text("newReminder.footnote")
                    .designFont(.footnote, 13)
                    .foregroundStyle(Color(.fg2))
                    .padding(.horizontal, 4)
                addButton(scale: scale)
                if let editing, delete != nil { deleteButton(editing, scale: scale) }
            }
            .padding(.top, 10)
            .padding(.horizontal, 20)
            .padding(.bottom, 36)
        }
        .foregroundStyle(Color(.fg))
        .background(Color(.bg))
        .presentationDetents([.large])
        .presentationCornerRadius(38)
        .presentationBackground(Color(.bg))
        .confirmationDialog(
            Text(
                "reminders.delete.confirm.title \(editing.map { ReminderText.time(hour: $0.hour, minute: $0.minute) } ?? "")"
            ),
            isPresented: $isConfirmingDelete, titleVisibility: .visible
        ) {
            Button("detail.delete", role: .destructive) {
                Task {
                    await delete?()
                    dismiss()
                }
            }
        } message: {
            Text("reminders.delete.confirm.message")
        }
    }

    /// A plain destructive text button under Save, only when editing.
    private func deleteButton(_ reminder: Reminder, scale: DesignScale) -> some View {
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
        .accessibilityLabel(ReminderText.deleteLabel(reminder, exerciseName: exerciseName(reminder.exerciseID)))
        .accessibilityIdentifier("newReminder.deleteButton")
    }

    private func exerciseName(_ id: String) -> String {
        guard let exercise = exercises.first(where: { $0.id == id }) else {
            return String(localized: "reminders.exercise.missing")
        }
        return ExerciseText.name(of: exercise, custom: dependencies.customExercises.record(withID: id))
    }

    private func label(_ key: LocalizedStringKey) -> some View {
        Text(key).designFont(.subheadline, 15, weight: .semibold).foregroundStyle(Color(.fg2))
    }

    private func timeSection(scale: DesignScale) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                label("newReminder.time")
                Spacer(minLength: 8)
                Text(verbatim: ReminderText.time(hour: viewModel.hour, minute: viewModel.minute))
                    .designFont(.subheadline, 15, weight: .semibold)
                    .monospacedDigit()
                    .foregroundStyle(Color(.fg2))
                    .accessibilityIdentifier("newReminder.timeValue")
            }
            DatePicker("newReminder.time", selection: $viewModel.time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .frame(height: scale(190, 380))
                .clipped()
                .background(Color(.surface))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .accessibilityIdentifier("newReminder.timePicker")
        }
    }

    private var exerciseLabel: some View {
        Text("newReminder.exercise")
            .designFont(.body, 17, weight: .medium)
            .foregroundStyle(Color(.fg))
    }

    private func exerciseValue(_ exercise: Exercise) -> some View {
        Text(verbatim: ExerciseText.name(
            of: exercise, custom: dependencies.customExercises.record(withID: exercise.id)
        ))
        .designFont(.body, 17)
        .foregroundStyle(Color(.fg2))
        .accessibilityIdentifier("newReminder.exerciseValue")
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Color(.fg2))
            .accessibilityHidden(true)
    }

    private func exerciseRow(scale: DesignScale) -> some View {
        let selected = exercises.first { $0.id == viewModel.exerciseID } ?? .coherent
        return Menu {
            ForEach(exercises) { exercise in
                Button {
                    viewModel.exerciseID = exercise.id
                } label: {
                    let name = ExerciseText.name(of: exercise, custom: dependencies.customExercises
                        .record(withID: exercise.id))
                    if exercise.id == viewModel.exerciseID {
                        Label(name, systemImage: "checkmark")
                    } else {
                        Text(verbatim: name)
                    }
                }
            }
        } label: {
            // Side by side as drawn; one under the other when a long language leaves no room for both.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    exerciseLabel.fixedSize()
                    Spacer(minLength: 0)
                    exerciseValue(selected).fixedSize()
                    chevron
                }
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        exerciseLabel
                        exerciseValue(selected)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    chevron
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: scale(52, 88))
            .background(Color(.surface))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .accessibilityIdentifier("newReminder.exerciseRow")
    }

    private func repeatSection(scale: DesignScale) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                label("newReminder.repeat")
                Spacer(minLength: 8)
                Text(verbatim: ReminderText.summary(viewModel.summary))
                    .designFont(.subheadline, 15, weight: .semibold)
                    .foregroundStyle(Color(.fg2))
                    .accessibilityIdentifier("newReminder.repeatSummary")
            }
            let side = scale(44, 88)
            let circles = ForEach(Reminder.displayOrder, id: \.self) { day in
                let isOn = viewModel.weekdays.contains(day)
                Button { viewModel.toggle(day) } label: {
                    Text(verbatim: ReminderText.letter(of: day))
                        .designFont(.body, 17, weight: isOn ? .bold : .medium)
                        .foregroundStyle(Color(isOn ? .bg : .fg2))
                        .frame(width: side, height: side)
                        .background(Circle().fill(isOn ? Color(.fg) : .clear))
                        .overlay(Circle().strokeBorder(
                            Color(.outline), style: StrokeStyle(lineWidth: 2, dash: isOn ? [] : [3, 3])
                        ).opacity(isOn ? 0 : 1))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ReminderText.dayName(of: day))
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("newReminder.day.\(day)")
            }
            if scale.isAccessibility {
                WrappingLayout(spacing: 8) { circles }
            } else {
                HStack { circles.frame(maxWidth: .infinity) }
            }
        }
    }

    private func addButton(scale: DesignScale) -> some View {
        Button {
            guard !isSaving else { return }
            isSaving = true
            Task {
                _ = await add((viewModel.hour, viewModel.minute), viewModel.exerciseID, viewModel.weekdays)
                dismiss()
            }
        } label: {
            Text(editing == nil ? "newReminder.add" : "editReminder.save")
                .designFont(.title3, 19, weight: .semibold)
                .foregroundStyle(Color(.bg))
                .frame(maxWidth: .infinity, minHeight: scale(54, 96))
                .background(Capsule().fill(Color(.fg)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!viewModel.canAdd || isSaving)
        .opacity(viewModel.canAdd && !isSaving ? 1 : 0.4)
        .padding(.top, 8)
        .accessibilityIdentifier("newReminder.addButton")
    }
}
