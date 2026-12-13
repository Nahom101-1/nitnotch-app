//
//  GitHubActionsWatcher.swift
//  NitNotch
//
//  CI runs in the repos the user lists: when one finishes, the notch says whether it
//  passed or failed, and clicking opens the run. Polls once a minute per repo while the
//  switch is on and the displays are awake; runs that were already finished when it
//  started are never announced.
//

import AppKit
import Combine
import Defaults

struct WorkflowRun: Decodable, Equatable {
    let id: Int
    let name: String?
    let headBranch: String?
    let status: String?
    let conclusion: String?
    let htmlURL: URL
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name, status, conclusion
        case headBranch = "head_branch"
        case htmlURL = "html_url"
        case createdAt = "created_at"
    }

    var isFinished: Bool { status == "completed" }
}

@MainActor
final class GitHubActionsWatcher: ObservableObject {
    static let shared = GitHubActionsWatcher()

    @Published private(set) var lastCheck: Date?
    @Published private(set) var problem: String?
    /// Whether a token is saved, so Settings doesn't read the Keychain on every redraw.
    @Published private(set) var hasToken = false

    private static let keychainService = "com.nahom101.nitnotch.github"
    private var known: [Int: Bool] = [:] // run id → finished
    private var since = Date()
    private var task: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    /// Read once, then kept in memory.
    private var cachedToken: String?

    var token: String? {
        get { cachedToken }
        set {
            if let newValue, !newValue.isEmpty {
                Keychain.write(newValue, account: "token", service: Self.keychainService)
                cachedToken = newValue
            } else {
                Keychain.delete(account: "token", service: Self.keychainService)
                cachedToken = nil
            }
            hasToken = cachedToken != nil
            restart()
        }
    }

    func start() {
        // Only touch the Keychain if the feature was ever turned on
        if Defaults[.githubAlerts] { loadToken() }
        Defaults.publisher(.githubAlerts).map(\.newValue)
            .combineLatest(Defaults.publisher(.githubRepos).map(\.newValue))
            .sink { [weak self] _, _ in self?.restart() }
            .store(in: &cancellables)
    }

    private func loadToken() {
        cachedToken = Keychain.read(account: "token", service: Self.keychainService)
        hasToken = cachedToken != nil
    }

    private func restart() {
        if Defaults[.githubAlerts], cachedToken == nil, !hasToken { loadToken() }
        task?.cancel()
        known = [:]
        since = Date()
        problem = nil
        guard Defaults[.githubAlerts], !Defaults[.githubRepos].isEmpty, token != nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                if !NitRuntime.shared.isDisplayAsleep { await self?.poll() }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    private func poll() async {
        guard let token else { return }
        for repo in Defaults[.githubRepos] {
            do {
                let runs = try await fetch(repo: repo, token: token)
                // Turned off or restarted while waiting: this answer belongs to the old watch
                guard !Task.isCancelled else { return }
                for run in Self.newlyFinished(runs, known: known, since: since) { announce(run, repo: repo) }
                for run in runs { known[run.id] = run.isFinished }
                problem = nil
            } catch {
                guard !Task.isCancelled, (error as? URLError)?.code != .cancelled else { return }
                problem = "\(repo): \(Self.describe(error))"
            }
        }
        if !Task.isCancelled { lastCheck = Date() }
    }

    /// Runs to announce: finished now, and either seen running before or started after we began.
    nonisolated static func newlyFinished(_ runs: [WorkflowRun], known: [Int: Bool], since: Date) -> [WorkflowRun] {
        runs.filter { run in
            // Only clear outcomes: passed, or failed in a way someone should look at
            guard run.isFinished, ["success", "failure", "timed_out", "startup_failure"].contains(run.conclusion ?? "")
            else { return false }
            if let wasFinished = known[run.id] { return !wasFinished }
            return run.createdAt >= since
        }
    }

    private func announce(_ run: WorkflowRun, repo: String) {
        let passed = run.conclusion == "success"
        let name = (repo as NSString).lastPathComponent
        let detail = [name, run.headBranch, run.name].compactMap { $0 }.joined(separator: " · ")
        PingCenter.shared.post(title: passed ? "CI passed" : "CI failed", detail: detail, status: passed ? .ok : .fail,
                               prominent: true, link: run.htmlURL, duration: passed ? 8 : 30,
                               tag: "ci-\(run.id)", badge: passed ? "Passed" : "Failed")
        Metrics.shared.count(.ciAlerts)
    }

    private func fetch(repo: String, token: String) async throws -> [WorkflowRun] {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/actions/runs?per_page=10") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw HTTPStatus(code: code) }
        return try Self.decode(data)
    }

    nonisolated static func decode(_ data: Data) throws -> [WorkflowRun] {
        struct Page: Decodable {
            let workflowRuns: [WorkflowRun]
            enum CodingKeys: String, CodingKey { case workflowRuns = "workflow_runs" }
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Page.self, from: data).workflowRuns
    }

    struct HTTPStatus: Error { let code: Int }

    nonisolated static func describe(_ error: Error) -> String {
        switch error {
        case let status as HTTPStatus where status.code == 401: "the token was rejected"
        case let status as HTTPStatus where status.code == 403: "not allowed (check the token's Actions permission)"
        case let status as HTTPStatus where status.code == 404: "repo not found, or the token can't see it"
        case let status as HTTPStatus: "GitHub answered \(status.code)"
        case let error as URLError where error.code == .notConnectedToInternet: "offline"
        default: "couldn't reach GitHub"
        }
    }
}
