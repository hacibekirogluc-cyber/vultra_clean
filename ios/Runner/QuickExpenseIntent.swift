import AppIntents
import Foundation

// Eylem Düğmesi / Siri / Arkaya Dokun ile uygulamayı açmadan harcama ekleme.
//
// Kestirme tutarı ve kategoriyi sorar, harcamayı UserDefaults'taki bir kuyruğa
// yazar. Flutter tarafı (lib/quick_expense.dart) uygulama açılınca ya da öne
// gelince kuyruğu harcamalara aktarır. Anahtar "flutter." önekli çünkü
// shared_preferences aynı UserDefaults'u bu önekle okur.

@available(iOS 16.0, *)
enum ExpenseCategory: String, AppEnum {
    case market, yemek, kahve, ulasim, yakit, fatura, kira, abonelik, saglik, eglence, giyim, egitim, seyahat, diger

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Category")

    static let caseDisplayRepresentations: [ExpenseCategory: DisplayRepresentation] = [
        .market: DisplayRepresentation(title: "Groceries", image: .init(systemName: "cart.fill")),
        .yemek: DisplayRepresentation(title: "Food", image: .init(systemName: "fork.knife")),
        .kahve: DisplayRepresentation(title: "Coffee", image: .init(systemName: "cup.and.saucer.fill")),
        .ulasim: DisplayRepresentation(title: "Transport", image: .init(systemName: "bus.fill")),
        .yakit: DisplayRepresentation(title: "Fuel", image: .init(systemName: "fuelpump.fill")),
        .fatura: DisplayRepresentation(title: "Bills", image: .init(systemName: "bolt.fill")),
        .kira: DisplayRepresentation(title: "Rent", image: .init(systemName: "key.fill")),
        .abonelik: DisplayRepresentation(title: "Subscriptions", image: .init(systemName: "arrow.triangle.2.circlepath")),
        .saglik: DisplayRepresentation(title: "Health", image: .init(systemName: "heart.fill")),
        .eglence: DisplayRepresentation(title: "Entertainment", image: .init(systemName: "film.fill")),
        .giyim: DisplayRepresentation(title: "Clothing", image: .init(systemName: "tshirt.fill")),
        .egitim: DisplayRepresentation(title: "Education", image: .init(systemName: "graduationcap.fill")),
        .seyahat: DisplayRepresentation(title: "Travel", image: .init(systemName: "airplane")),
        .diger: DisplayRepresentation(title: "Other", image: .init(systemName: "square.grid.2x2.fill")),
    ]

    /// Uygulamadaki kategori kimliği (lib/categories.dart).
    var appId: String {
        switch self {
        case .market: return "Market"
        case .yemek: return "Yemek"
        case .kahve: return "Kahve"
        case .ulasim: return "Ulaşım"
        case .yakit: return "Yakıt"
        case .fatura: return "Fatura"
        case .kira: return "Kira"
        case .abonelik: return "Abonelik"
        case .saglik: return "Sağlık"
        case .eglence: return "Eğlence"
        case .giyim: return "Giyim"
        case .egitim: return "Eğitim"
        case .seyahat: return "Seyahat"
        case .diger: return "Diğer"
        }
    }
}

@available(iOS 16.0, *)
struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Expense"
    static let description = IntentDescription("Log an expense in Vultra without opening the app.")
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Amount", requestValueDialog: IntentDialog("How much did you spend?"))
    var amount: Double

    @Parameter(title: "Category", requestValueDialog: IntentDialog("Which category?"))
    var category: ExpenseCategory

    @Parameter(title: "Note", default: "")
    var note: String

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$amount) to \(\.$category)") {
            \.$note
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let value = (amount * 100).rounded() / 100
        guard value > 0 else {
            return .result(dialog: IntentDialog("Enter an amount greater than zero."))
        }

        let defaults = UserDefaults.standard
        let key = "flutter.quick_expense_queue"
        var queue: [[String: Any]] = []
        if let raw = defaults.string(forKey: key),
           let data = raw.data(using: .utf8),
           let existing = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            queue = existing
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]
        iso.timeZone = .current
        queue.append([
            "amount": value,
            "category": category.appId,
            "note": note.trimmingCharacters(in: .whitespacesAndNewlines),
            "date": iso.string(from: Date()),
        ])
        if let data = try? JSONSerialization.data(withJSONObject: queue),
           let text = String(data: data, encoding: .utf8) {
            defaults.set(text, forKey: key)
        }

        // Para birimi uygulamadaki pazar seçimine göre (tr → TL, us → USD).
        let isUS = defaults.string(forKey: "flutter.market") == "us"
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: isUS ? "en_US" : "tr_TR")
        formatter.maximumFractionDigits = value == value.rounded() ? 0 : 2
        let money = formatter.string(from: NSNumber(value: value)) ?? "\(value)"

        return .result(dialog: IntentDialog("\(money) saved."))
    }
}

@available(iOS 16.0, *)
struct VultraShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddExpenseIntent(),
            phrases: [
                "Add an expense in \(.applicationName)",
                "Log spending in \(.applicationName)",
                "\(.applicationName) expense",
            ],
            shortTitle: "Add Expense",
            systemImageName: "plus.circle.fill"
        )
    }
}
