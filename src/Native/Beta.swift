import Foundation
import StoreKit

/// The public TestFlight beta (roadmap 1.3).
enum Beta {
    /// The external group's public link. Nil until that group opens, which hides
    /// "Join the Beta" in Settings.
    static let joinURL: URL? = nil

    /// TestFlight builds already are the beta, so they don't offer to join it.
    static var isTestFlight: Bool {
        get async {
            guard let result = try? await AppTransaction.shared else { return false }
            switch result {
            case .verified(let transaction), .unverified(let transaction, _):
                return transaction.environment == .sandbox
            }
        }
    }
}
