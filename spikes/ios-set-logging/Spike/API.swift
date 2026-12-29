import Foundation

// Wire shapes of the existing API, only what this screen needs.
struct SetDTO: Codable {
    var order: Int
    var setType: String
    var reps: Int
    var weight: Double
    var rir: Int?
    var repsLeft: Int?
    var repsRight: Int?
    var weightLeft: Double?
    var weightRight: Double?
    var rirLeft: Int?
    var rirRight: Int?
    var rest: Int?
    var completedAt: String?
}

struct ExerciseDTO: Codable {
    var exerciseId: String
    var exerciseName: String
    var equipment: String
    var isUnilateral: Bool
    var sets: [SetDTO]
}

struct Suggested: Decodable {
    var cycleId: String
    var workoutDayId: String
    var workoutDayName: String
    var plannedHomeGymId: String?
    var exercises: [ExerciseDTO]
}

struct Template: Decodable, Identifiable {
    var id: String
    var name: String
    var recommendedGymId: String?
    var exercises: [ExerciseDTO]?
}

struct SavePayload: Encodable {
    struct Exercise: Encodable {
        var exerciseId: String
        var order: Int
        var sets: [SetDTO]
    }
    var date: String
    var localDate: String
    var totalDuration: Int
    var isFreeWorkout: Bool
    var homeGymId: String?
    var cycleId: String?
    var workoutDayId: String?
    var originTemplateId: String?
    var exercises: [Exercise]
}

struct APIError: LocalizedError {
    var status: Int
    var body: String
    var errorDescription: String? { "HTTP \(status): \(body)" }
}

/// Cookie auth exactly as the web client does it: URLSession keeps the httpOnly cookies,
/// the CSRF cookie is echoed as a header, one refresh is tried on 401.
actor API {
    static let shared = API()
    static let defaultBase = "https://workout.nikobjelic.com/api"
    // Read on every request: a restored workout saves without ever showing the start screen.
    private var base: URL {
        URL(string: UserDefaults.standard.string(forKey: "baseURL") ?? Self.defaultBase)!
    }
    private var refreshing: Task<Bool, Never>?

    func login(email: String, password: String) async throws {
        _ = try await send("auth/login", method: "POST",
                           body: try JSONEncoder().encode(["email": email, "password": password]))
    }

    func logout() async {
        _ = try? await send("auth/logout", method: "POST")
    }

    func suggested() async throws -> Suggested? {
        let data = try await send("workouts/suggested")
        if data.isEmpty { return nil }
        return try JSONDecoder().decode(Suggested.self, from: data)
    }

    func templates() async throws -> [Template] {
        try JSONDecoder().decode([Template].self, from: try await send("workout-templates"))
    }

    func save(_ payload: SavePayload) async throws {
        _ = try await send("workouts", method: "POST", body: try JSONEncoder().encode(payload))
    }

    private func send(_ path: String, method: String = "GET", body: Data? = nil,
                      retry: Bool = true) async throws -> Data {
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(TimeZone.current.identifier, forHTTPHeaderField: "X-Timezone")
        request.setValue("de", forHTTPHeaderField: "X-Locale")
        if method != "GET",
           let csrf = HTTPCookieStorage.shared.cookies(for: base)?.first(where: { $0.name == "csrf_token" }) {
            request.setValue(csrf.value, forHTTPHeaderField: "X-CSRF-Token")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401, retry, !path.hasPrefix("auth/"), await refresh() {
            return try await send(path, method: method, body: body, retry: false)
        }
        guard (200..<300).contains(status) else {
            throw APIError(status: status, body: String(decoding: data, as: UTF8.self))
        }
        return data
    }

    // Concurrent 401s share one refresh: the server rotates the token on use.
    private func refresh() async -> Bool {
        if let refreshing { return await refreshing.value }
        let task = Task { (try? await send("auth/refresh", method: "POST", retry: false)) != nil }
        refreshing = task
        let ok = await task.value
        refreshing = nil
        return ok
    }
}
