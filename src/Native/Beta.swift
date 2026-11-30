import Foundation
import StoreKit

/// The public TestFlight beta.
enum Beta {
    /// The external group's public link. Setting it to nil hides "Join the Beta" in Settings.
    static let joinURL: URL? = URL(string: "https://testflight.apple.com/join/sQmpDCBZ")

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
