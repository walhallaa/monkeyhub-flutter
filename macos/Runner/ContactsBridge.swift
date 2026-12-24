import Cocoa
import Contacts
import FlutterMacOS

/// Reads the address book for contact sync (docs/design/contact-sync.md).
/// The same as `ios/Runner/ContactsBridge.swift` apart from the imports and
/// how Settings opens; keep the two in step.
///
/// Names and emails only, handed to Dart and kept nowhere here. Phone numbers,
/// photos and notes are never fetched, because nothing uses them.
final class ContactsBridge: NSObject {
    static func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "monkeyhub/contacts",
                                           binaryMessenger: messenger)
        channel.setMethodCallHandler { call, result in
            switch call.method {
            case "status":
                result(status())
            case "request":
                CNContactStore().requestAccess(for: .contacts) { _, _ in
                    DispatchQueue.main.async { result(status()) }
                }
            case "read":
                // Off the main thread: a few thousand cards take a moment.
                DispatchQueue.global(qos: .userInitiated).async {
                    let people = read()
                    DispatchQueue.main.async { result(people) }
                }
            case "openSettings":
                openSettings(result)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    private static func status() -> String {
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .notDetermined: return "ask"
        case .denied, .restricted: return "denied"
        // Includes iOS 18's "limited": the store simply returns the chosen few.
        default: return "granted"
        }
    }

    private static func openSettings(_ result: @escaping FlutterResult) {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Contacts"
        ) else { return result(false) }
        result(NSWorkspace.shared.open(url))
    }

    private static func read() -> [[String: Any]]? {
        let keys: [CNKeyDescriptor] = [
            CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
            CNContactOrganizationNameKey as CNKeyDescriptor,
            CNContactEmailAddressesKey as CNKeyDescriptor,
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.sortOrder = .userDefault
        var people: [[String: Any]] = []
        do {
            try CNContactStore().enumerateContacts(with: request) { contact, _ in
                let name = CNContactFormatter.string(from: contact, style: .fullName)
                    ?? contact.organizationName
                guard !name.isEmpty else { return }
                people.append([
                    "id": contact.identifier,
                    "name": name,
                    "emails": contact.emailAddresses.map { $0.value as String },
                ])
            }
        } catch {
            return nil
        }
        return people
    }
}
