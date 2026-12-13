//
//  PolarClient.swift
//  NitNotch
//
//  Polar's customer licence-key endpoints. They take no secret: the key and the
//  organisation ID are enough, so nothing private ships in the app.
//

import Foundation

enum LicenceError: Error, Equatable {
    /// Polar doesn't know the key, or it was revoked or disabled (a subscription that ended).
    case notFound
    /// The key exists but can't be activated here: revoked, or on too many Macs.
    case notPermitted
    /// Offline, rate-limited or a server error; try again later.
    case unavailable
}

protocol LicenceAPI: Sendable {
    /// Returns the new activation's ID.
    func activate(key: String, label: String) async throws -> String
    func validate(key: String, activationID: String) async throws
    func deactivate(key: String, activationID: String) async throws
}

struct PolarClient: LicenceAPI {
    let organizationID: String
    var baseURL = URL(string: "https://api.polar.sh")!
    var session: URLSession = .shared

    func activate(key: String, label: String) async throws -> String {
        let data = try await post("activate", ["key": key, "organization_id": organizationID, "label": label])
        struct Activation: Decodable { let id: String }
        guard let activation = try? JSONDecoder().decode(Activation.self, from: data) else {
            throw LicenceError.unavailable
        }
        return activation.id
    }

    func validate(key: String, activationID: String) async throws {
        let data = try await post("validate", ["key": key, "organization_id": organizationID,
                                               "activation_id": activationID])
        struct Validated: Decodable { let status: String }
        // Only "granted" validates; Polar answers 404 for the rest, but don't rely on it
        guard (try? JSONDecoder().decode(Validated.self, from: data))?.status == "granted" else {
            throw LicenceError.notFound
        }
    }

    func deactivate(key: String, activationID: String) async throws {
        _ = try await post("deactivate", ["key": key, "organization_id": organizationID,
                                          "activation_id": activationID])
    }

    private func post(_ action: String, _ body: [String: String]) async throws -> Data {
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/customer-portal/license-keys/\(action)"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        request.timeoutInterval = 20
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw LicenceError.unavailable
        }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200..<300: return data
        case 403: throw LicenceError.notPermitted
        case 404, 422: throw LicenceError.notFound
        default: throw LicenceError.unavailable
        }
    }
}
