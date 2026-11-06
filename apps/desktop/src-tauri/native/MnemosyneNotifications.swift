import Foundation
import UserNotifications

func run() async {
    let arguments = Array(CommandLine.arguments.dropFirst())
    guard let command = arguments.first else {
        exit(2)
    }
    do {
        let center = UNUserNotificationCenter.current()
        switch command {
        case "request-permission":
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            print(granted ? "granted" : "denied")
        case "permission-status":
            let settings = await center.notificationSettings()
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                print("granted")
            default:
                print("denied")
            }
        case "schedule":
            guard arguments.count == 6, let seconds = Double(arguments[5]) else {
                exit(2)
            }
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            guard granted else {
                exit(3)
            }
            let content = UNMutableNotificationContent()
            content.title = arguments[1]
            content.body = arguments[2]
            content.sound = .default
            content.userInfo = ["deepLink": arguments[3]]
            let request = UNNotificationRequest(
                identifier: arguments[4],
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
            )
            try await center.add(request)
        case "cancel":
            guard arguments.count == 2 else {
                exit(2)
            }
            center.removePendingNotificationRequests(withIdentifiers: [arguments[1]])
        case "cancel-all":
            center.removeAllPendingNotificationRequests()
        default:
            exit(2)
        }
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
        exit(1)
    }
}

await run()
