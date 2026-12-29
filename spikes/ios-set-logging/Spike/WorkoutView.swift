import SwiftUI

struct Field: Hashable {
    enum Kind: Int { case weight, reps, rir }
    var row: UUID
    var side: Side
    var kind: Kind
}

struct WorkoutView: View {
    @Environment(Store.self) private var store
    @FocusState private var focus: Field?
    @State private var confirmFinish = false
    @State private var confirmDiscard = false
    @State private var reorder = false
    @State private var saving = false

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    if let session = store.session {
                        ForEach(Array(session.exercises.enumerated()), id: \.element.id) { e, exercise in
                            ExerciseSection(index: e, exercise: exercise, focus: $focus)
                        }
                    }
                }
                .listSectionSpacing(.compact)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: focus) { _, field in
                    if let field { withAnimation { proxy.scrollTo(field.row) } }
                }
            }
            .navigationTitle(store.session?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu("Mehr", systemImage: "ellipsis") {
                        Button("Übungen sortieren", systemImage: "arrow.up.arrow.down") { reorder = true }
                        Button("Verwerfen", systemImage: "trash", role: .destructive) { confirmDiscard = true }
                    }
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(store.session?.title ?? "").font(.headline)
                        if let start = store.session?.startedAt {
                            Text(start, style: .timer).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Beenden") {
                        focus = nil
                        if let problem = store.firstProblem { store.fail(problem) } else { confirmFinish = true }
                    }
                    .disabled(saving)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Button("Zurück", systemImage: "chevron.left") { move(-1) }
                    Button("Weiter", systemImage: "chevron.right") { move(1) }
                    Spacer()
                    Button("Loggen", systemImage: "checkmark.circle.fill") { logFocused() }
                    Button("Fertig") { focus = nil }
                }
            }
            .safeAreaInset(edge: .bottom) { RestBar() }
            .sheet(isPresented: $reorder) { ReorderView() }
            .confirmationDialog("Training beenden?", isPresented: $confirmFinish, titleVisibility: .visible) {
                Button("Speichern") { Task { await save() } }
            }
            .confirmationDialog("Training verwerfen?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Verwerfen", role: .destructive) { store.restEnds = nil; store.session = nil }
            }
            .alert("Hinweis", isPresented: Binding(get: { store.message != nil },
                                                   set: { if !$0 { store.message = nil } })) {
                Button("OK") {}
            } message: {
                Text(store.message ?? "")
            }
            // Typing over a prefilled value is the common case, so select it all on focus.
            // Every text field on this screen is numeric, so no filtering is needed.
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                guard let input = note.object as? UITextField else { return }
                DispatchQueue.main.async { input.selectAll(nil) }
            }
            .sensoryFeedback(.success, trigger: store.logTick)
            .sensoryFeedback(.error, trigger: store.errorTick)
        }
    }

    private var fields: [Field] {
        (store.session?.exercises ?? []).flatMap { e in
            e.rows.flatMap { row in
                (e.unilateral ? [Side.left, .right] : [.left]).flatMap { side in
                    [Field.Kind.weight, .reps, .rir]
                        .filter { !(row.warmup && $0 == .rir) }
                        .map { Field(row: row.id, side: side, kind: $0) }
                }
            }
        }
    }

    private func move(_ step: Int) {
        let all = fields
        guard let focus, let i = all.firstIndex(of: focus), all.indices.contains(i + step) else { return }
        self.focus = all[i + step]
    }

    private func logFocused() {
        guard let row = focus?.row, let exercises = store.session?.exercises else { return }
        for (e, exercise) in exercises.enumerated() {
            if let r = exercise.rows.firstIndex(where: { $0.id == row }), !exercise.rows[r].logged {
                store.toggleLog(exercise: e, row: r)
                if store.session?.exercises[e].rows[r].logged == true { focus = nil }
            }
        }
    }

    private func save() async {
        guard let payload = store.payload() else { return }
        saving = true
        do {
            try await API.shared.save(payload)
            store.restEnds = nil
            store.session = nil
        } catch {
            store.fail(error.localizedDescription)
        }
        saving = false
    }
}

struct ExerciseSection: View {
    @Environment(Store.self) private var store
    var index: Int
    var exercise: ExerciseState
    var focus: FocusState<Field?>.Binding

    var body: some View {
        Section {
            ForEach(Array(exercise.rows.enumerated()), id: \.element.id) { r, row in
                SetRowView(exercise: index, index: r, row: row, unilateral: exercise.unilateral, focus: focus)
                    .swipeActions(edge: .leading) {
                        Button(row.logged ? "Zurück" : "Loggen",
                               systemImage: row.logged ? "arrow.uturn.backward" : "checkmark") {
                            store.toggleLog(exercise: index, row: r)
                        }
                        .tint(.green)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Löschen", systemImage: "trash", role: .destructive) {
                            withAnimation { _ = store.session?.exercises[index].rows.remove(at: r) }
                        }
                        Button("Aufwärmen", systemImage: "flame") {
                            store.session?.exercises[index].rows[r].warmup.toggle()
                        }
                        .tint(.orange)
                    }
            }
            Button("Satz hinzufügen", systemImage: "plus") {
                withAnimation { store.addSet(exercise: index) }
            }
        } header: {
            HStack {
                Text(exercise.name)
                Spacer()
                Text("\(exercise.rows.filter(\.logged).count)/\(exercise.rows.count)").monospacedDigit()
            }
        }
    }
}

struct SetRowView: View {
    @Environment(Store.self) private var store
    var exercise: Int
    var index: Int
    var row: SetRow
    var unilateral: Bool
    var focus: FocusState<Field?>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if row.warmup {
                    Image(systemName: "flame.fill").foregroundStyle(.orange)
                } else {
                    Text("\(index + 1)").foregroundStyle(.secondary)
                }
            }
            .frame(width: 20)
            VStack(spacing: 6) {
                sideRow(.left, label: unilateral ? "L" : nil)
                if unilateral { sideRow(.right, label: "R") }
            }
            Button {
                store.toggleLog(exercise: exercise, row: index)
            } label: {
                Image(systemName: row.logged ? "checkmark.circle.fill" : "circle")
                    .font(.title)
                    .foregroundStyle(row.logged ? Color.green : .secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(row.logged ? "Satz \(index + 1) geloggt" : "Satz \(index + 1) loggen")
        }
        .listRowBackground(row.logged ? Color.green.opacity(0.12) : nil)
        .animation(.snappy, value: row.logged)
    }

    private func sideRow(_ side: Side, label: String?) -> some View {
        HStack(spacing: 6) {
            if let label { Text(label).font(.caption).foregroundStyle(.secondary) }
            field(side, .weight, \.weight, "kg", .decimalPad)
            field(side, .reps, \.reps, "Wdh", .numberPad)
            if row.warmup {
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            } else {
                field(side, .rir, \.rir, "RIR", .numberPad)
            }
        }
    }

    private func field(_ side: Side, _ kind: Field.Kind, _ path: WritableKeyPath<Values, String>,
                       _ unit: String, _ keyboard: UIKeyboardType) -> some View {
        let id = Field(row: row.id, side: side, kind: kind)
        let text = Binding<String>(
            get: {
                let values = side == .left ? row.left : row.right
                return values[keyPath: path]
            },
            set: { new in
                // Look the row up by id: a deleted or moved row must not be written to.
                guard var exercises = store.session?.exercises, exercises.indices.contains(exercise),
                      let r = exercises[exercise].rows.firstIndex(where: { $0.id == row.id }) else { return }
                if side == .left {
                    // The left side ghost-fills the right until the right differs.
                    let mirrored = exercises[exercise].rows[r].right[keyPath: path]
                        == exercises[exercise].rows[r].left[keyPath: path]
                    exercises[exercise].rows[r].left[keyPath: path] = new
                    if mirrored { exercises[exercise].rows[r].right[keyPath: path] = new }
                } else {
                    exercises[exercise].rows[r].right[keyPath: path] = new
                }
                store.session?.exercises = exercises
            })
        return VStack(spacing: 0) {
            TextField("–", text: text)
                .keyboardType(keyboard)
                .multilineTextAlignment(.center)
                .font(.title3.monospacedDigit())
                .focused(focus, equals: id)
            Text(unit).font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        .contentShape(.rect)
        .onTapGesture { focus.wrappedValue = id }
    }
}

struct RestBar: View {
    @Environment(Store.self) private var store
    @State private var done = 0

    var body: some View {
        if let ends = store.restEnds {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                let left = max(0, Int(ends.timeIntervalSince(context.date).rounded(.up)))
                HStack(spacing: 12) {
                    Image(systemName: "timer")
                    Text(left > 0 ? String(format: "Pause %d:%02d", left / 60, left % 60) : "Weiter geht's")
                        .font(.headline.monospacedDigit())
                    ProgressView(value: Double(left), total: Double(max(store.restTotal, left, 1)))
                    Button("+15") { store.restEnds = max(ends, .now).addingTimeInterval(15) }
                    Button("Aus", systemImage: "xmark") { store.restEnds = nil }.labelStyle(.iconOnly)
                }
                .padding()
                .background(.bar, in: .capsule)
                .padding(.horizontal)
            }
            .task(id: ends) {
                let wait = ends.timeIntervalSinceNow
                guard wait > 0 else { return }
                try? await Task.sleep(for: .seconds(wait))
                if !Task.isCancelled { done += 1 }
            }
            .sensoryFeedback(.warning, trigger: done)
        }
    }
}

struct ReorderView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.session?.exercises ?? []) { Text($0.name) }
                    .onMove { store.session?.exercises.move(fromOffsets: $0, toOffset: $1) }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reihenfolge")
            .toolbar { Button("Fertig") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}
