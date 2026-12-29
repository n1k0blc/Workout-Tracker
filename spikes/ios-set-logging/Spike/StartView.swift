import SwiftUI

/// Login and picking what to train. Throwaway: only here to get at real data.
struct StartView: View {
    @Environment(Store.self) private var store
    @AppStorage("baseURL") private var baseURL = API.defaultBase
    @State private var email = ""
    @State private var password = ""
    @State private var loggedIn = false
    @State private var busy = false
    @State private var suggested: Suggested?
    @State private var templates: [Template] = []
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if loggedIn { picker } else { login }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(loggedIn ? "Training" : "Anmelden")
            .overlay { if busy { ProgressView() } }
            .refreshable { await load() }
            .task { await start() }
        }
    }

    @ViewBuilder private var login: some View {
        Section {
            TextField("E-Mail", text: $email)
                .textContentType(.username).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField("Passwort", text: $password).textContentType(.password)
            Button("Anmelden") {
                Task {
                    await run {
                        try await API.shared.login(email: email, password: password)
                        password = ""
                    }
                    if error == nil { await load() }
                }
            }
        }
        Section("Server") {
            TextField("API-URL", text: $baseURL)
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        }
    }

    @ViewBuilder private var picker: some View {
        Section("Heute") {
            if let s = suggested {
                Button(s.workoutDayName) {
                    store.session = Session(title: s.workoutDayName, cycleId: s.cycleId,
                                            workoutDayId: s.workoutDayId, homeGymId: s.plannedHomeGymId,
                                            exercises: s.exercises.map(ExerciseState.init))
                }
            } else {
                Text("Heute ist nichts geplant.").foregroundStyle(.secondary)
            }
        }
        Section("Vorlagen") {
            ForEach(templates) { t in
                Button(t.name) {
                    store.session = Session(title: t.name, templateId: t.id, homeGymId: t.recommendedGymId,
                                            exercises: (t.exercises ?? []).map(ExerciseState.init))
                }
            }
        }
        Button("Abmelden", role: .destructive) {
            Task { await API.shared.logout(); loggedIn = false }
        }
    }

    private func start() async {
        #if DEBUG
        // Lets an agent sign in to a local backend in the simulator without typing.
        let env = ProcessInfo.processInfo.environment
        if let url = env["SPIKE_API"], let mail = env["SPIKE_EMAIL"], let pass = env["SPIKE_PASSWORD"] {
            baseURL = url
            await run { try await API.shared.login(email: mail, password: pass) }
        }
        #endif
        await load()
        if !loggedIn { error = nil }
    }

    private func load() async {
        await run {
            suggested = try await API.shared.suggested()
            templates = try await API.shared.templates()
            loggedIn = true
        }
    }

    private func run(_ work: () async throws -> Void) async {
        busy = true
        error = nil
        do { try await work() } catch { self.error = error.localizedDescription }
        busy = false
    }
}
