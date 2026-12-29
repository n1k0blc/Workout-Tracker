import SwiftUI

enum Side: String, Codable { case left, right }

/// What is typed for one side of a set. A bilateral set only uses `left`.
struct Values: Codable, Equatable {
    var weight = ""
    var reps = ""
    var rir = ""
}

struct SetRow: Codable, Identifiable {
    var id = UUID()
    var warmup = false
    var left = Values()
    var right = Values()
    var plannedRest = 90
    var completedAt: Date?
    var rest: Int?
    var logged: Bool { completedAt != nil }
}

struct ExerciseState: Codable, Identifiable {
    var id = UUID()
    var exerciseId: String
    var name: String
    var bodyweight: Bool
    var unilateral: Bool
    var rows: [SetRow]
    var complete: Bool { rows.allSatisfy(\.logged) }
}

struct Session: Codable {
    var title: String
    var startedAt = Date()
    var cycleId: String?
    var workoutDayId: String?
    var templateId: String?
    var homeGymId: String?
    var exercises: [ExerciseState]
}

extension ExerciseState {
    init(_ dto: ExerciseDTO) {
        func text(_ d: Double?) -> String {
            guard let d else { return "" }
            return d.formatted(.number.grouping(.never).precision(.fractionLength(0...3)))
        }
        func text(_ i: Int?) -> String { i.map(String.init) ?? "" }
        self.init(
            exerciseId: dto.exerciseId,
            name: dto.exerciseName,
            bodyweight: dto.equipment == "BODYWEIGHT",
            unilateral: dto.isUnilateral,
            rows: dto.sets.map { s in
                SetRow(
                    warmup: s.setType == "WARMUP",
                    left: Values(weight: text(s.weightLeft ?? s.weight), reps: text(s.repsLeft ?? s.reps),
                                 rir: text(s.rirLeft ?? s.rir)),
                    right: Values(weight: text(s.weightRight ?? s.weight), reps: text(s.repsRight ?? s.reps),
                                  rir: text(s.rirRight ?? s.rir)),
                    plannedRest: s.rest ?? 90)
            })
    }
}

func number(_ text: String) -> Double? {
    Double(text.replacingOccurrences(of: ",", with: "."))
}

@MainActor @Observable
final class Store {
    var session: Session? { didSet { persist() } }
    var restEnds: Date?
    var restTotal = 90
    var message: String?
    /// Bumped to fire the matching haptic.
    var logTick = 0
    var errorTick = 0

    init() {
        if let data = UserDefaults.standard.data(forKey: "session") {
            session = try? JSONDecoder().decode(Session.self, from: data)
        }
    }

    private func persist() {
        if let session, let data = try? JSONEncoder().encode(session) {
            UserDefaults.standard.set(data, forKey: "session")
        } else {
            UserDefaults.standard.removeObject(forKey: "session")
        }
    }

    func fail(_ text: String) {
        message = text
        errorTick += 1
    }

    /// Same rules as the web's `checkSetForLogging`.
    private func problem(_ v: Values, warmup: Bool, bodyweight: Bool) -> String? {
        guard let w = number(v.weight) else { return "Gewicht fehlt" }
        if w < 0 || w > 1000 { return "Gewicht ungültig" }
        if w == 0 && !bodyweight { return "0 kg geht nur mit Körpergewicht" }
        guard let reps = Int(v.reps), (1...1000).contains(reps) else { return "Wiederholungen fehlen" }
        if !warmup, Int(v.rir).map({ !(0...10).contains($0) }) ?? true { return "RIR fehlt" }
        return nil
    }

    func toggleLog(exercise e: Int, row r: Int) {
        guard var s = session else { return }
        var exercise = s.exercises[e]
        var row = exercise.rows[r]
        if row.logged {
            row.completedAt = nil
            row.rest = nil
        } else {
            if e > 0 && !s.exercises[e - 1].complete {
                return fail("Erst \(s.exercises[e - 1].name) abschließen oder diese Übung nach oben ziehen.")
            }
            if exercise.rows[..<r].contains(where: { !$0.logged }) {
                return fail("Erst die Sätze davor loggen oder wegwischen.")
            }
            let sides = exercise.unilateral ? [row.left, row.right] : [row.left]
            for v in sides {
                if let p = problem(v, warmup: row.warmup, bodyweight: exercise.bodyweight) { return fail(p) }
            }
            // The rest after the previously logged set is the gap that just ended.
            let done = s.exercises.indices.flatMap { i in
                s.exercises[i].rows.indices.compactMap { j in
                    s.exercises[i].rows[j].completedAt.map { (i, j, $0) }
                }
            }
            if let last = done.max(by: { $0.2 < $1.2 }) {
                let gap = Int(Date().timeIntervalSince(last.2))
                if last.0 == e { exercise.rows[last.1].rest = gap } else { s.exercises[last.0].rows[last.1].rest = gap }
            }
            row.completedAt = Date()
            restTotal = row.plannedRest
            restEnds = Date().addingTimeInterval(TimeInterval(row.plannedRest))
            logTick += 1
        }
        exercise.rows[r] = row
        s.exercises[e] = exercise
        session = s
    }

    func addSet(exercise e: Int) {
        guard let exercise = session?.exercises[e] else { return }
        var row = exercise.rows.last(where: \.logged) ?? exercise.rows.last ?? SetRow()
        row.id = UUID()
        row.warmup = false
        row.completedAt = nil
        row.rest = nil
        session?.exercises[e].rows.append(row)
    }

    var firstProblem: String? {
        guard let s = session else { return nil }
        for e in s.exercises where !e.complete {
            return "\(e.name): Satz \((e.rows.firstIndex { !$0.logged } ?? 0) + 1) ist noch offen."
        }
        return s.exercises.allSatisfy { $0.rows.isEmpty } ? "Noch kein Satz geloggt." : nil
    }

    func payload() -> SavePayload? {
        guard let s = session else { return nil }
        let exercises = s.exercises.filter { !$0.rows.isEmpty }.enumerated().map { index, e in
            SavePayload.Exercise(exerciseId: e.exerciseId, order: index + 1, sets: e.rows.enumerated().map { n, row in
                let l = row.left, r = e.unilateral ? row.right : row.left
                let lw = number(l.weight) ?? 0, rw = number(r.weight) ?? 0
                let lr = Int(l.reps) ?? 0, rr = Int(r.reps) ?? 0
                let lrir = row.warmup ? nil : Int(l.rir), rrir = row.warmup ? nil : Int(r.rir)
                var set = SetDTO(order: n + 1, setType: row.warmup ? "WARMUP" : "WORKING",
                                 reps: lr, weight: lw, rir: lrir,
                                 rest: row.rest ?? row.plannedRest,
                                 completedAt: row.completedAt?.ISO8601Format())
                if e.unilateral {
                    // The server derives the aggregate from the sides.
                    set.repsLeft = lr; set.repsRight = rr
                    set.weightLeft = lw; set.weightRight = rw
                    set.rirLeft = lrir; set.rirRight = rrir
                }
                return set
            })
        }
        return SavePayload(
            date: s.startedAt.ISO8601Format(), localDate: localDay(Date()),
            totalDuration: Int(Date().timeIntervalSince(s.startedAt)),
            isFreeWorkout: s.cycleId == nil, homeGymId: s.homeGymId, cycleId: s.cycleId,
            workoutDayId: s.workoutDayId, originTemplateId: s.templateId, exercises: exercises)
    }

    private func localDay(_ date: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
