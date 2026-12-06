import SafariServices
import UIKit
import WebKit
import UserNotifications

final class DashboardViewController: UIViewController, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler, UNUserNotificationCenterDelegate {
    private var webView: WKWebView!
    private let settingsButton = UIButton(type: .system)
    private let notificationsEnabledKey = "agendaLocalNotificationsEnabled"
    private var agendaEvents: [AgendaEvent] = []
    private var pendingNotificationDate: String?

    private struct AgendaEvent: Decodable {
        let id: String
        let title: String
        let date: String
        let time: String?
        let kind: String
        let rep: String?
        let done: [String]?
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? .black
                : UIColor(red: 0.953, green: 0.969, blue: 0.957, alpha: 1)
        }

        let configuration = WKWebViewConfiguration()
        // Keep localStorage on disk across app launches. This is the app's local
        // WebKit store; the dashboard does not send its data to a backend.
        configuration.websiteDataStore = .default()
        configuration.userContentController.add(self, name: "theme")
        configuration.userContentController.add(self, name: "notifications")
        configuration.userContentController.add(self, name: "calendarEvents")
        UNUserNotificationCenter.current().delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(applicationDidBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.scrollView.backgroundColor = .black
        webView.uiDelegate = self
        webView.navigationDelegate = self
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        self.webView = webView
        installSettingsButton()

        guard let pageURL = Bundle.main.url(forResource: "Tableau_de_bord", withExtension: "html") else {
            assertionFailure("Tableau_de_bord.html is missing from the app bundle")
            return
        }
        webView.loadFileURL(pageURL, allowingReadAccessTo: pageURL.deletingLastPathComponent())
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        traitCollection.userInterfaceStyle == .dark ? .lightContent : .darkContent
    }

    private func installSettingsButton() {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.layer.cornerRadius = 22
        container.layer.shadowColor = UIColor.black.cgColor
        container.layer.shadowOpacity = 0.18
        container.layer.shadowRadius = 14
        container.layer.shadowOffset = CGSize(width: 0, height: 6)
        view.addSubview(container)

        if #available(iOS 26.0, *) {
            var configuration = UIButton.Configuration.glass()
            configuration.image = UIImage(systemName: "gearshape.fill")
            configuration.baseForegroundColor = UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 0.18, green: 0.90, blue: 0.62, alpha: 1)
                    : UIColor(red: 0.08, green: 0.48, blue: 0.31, alpha: 1)
            }
            configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
            configuration.contentInsets = .zero
            settingsButton.configuration = configuration
        } else {
            let material = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
            material.translatesAutoresizingMaskIntoConstraints = false
            material.layer.cornerRadius = 22
            material.clipsToBounds = true
            container.addSubview(material)
            NSLayoutConstraint.activate([
                material.topAnchor.constraint(equalTo: container.topAnchor),
                material.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                material.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                material.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
            container.layer.borderWidth = 1
            container.layer.borderColor = UIColor.systemGreen.withAlphaComponent(0.28).cgColor

            var configuration = UIButton.Configuration.plain()
            configuration.image = UIImage(systemName: "gearshape.fill")
            configuration.baseForegroundColor = .systemGreen
            configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
            configuration.contentInsets = .zero
            settingsButton.configuration = configuration
        }

        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.accessibilityLabel = "Réglages"
        settingsButton.accessibilityHint = "Ouvre les réglages de l’application"
        settingsButton.isEnabled = false
        settingsButton.addTarget(self, action: #selector(openSettings), for: .touchUpInside)
        container.addSubview(settingsButton)

        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            container.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            container.widthAnchor.constraint(equalToConstant: 44),
            container.heightAnchor.constraint(equalToConstant: 44),
            settingsButton.topAnchor.constraint(equalTo: container.topAnchor),
            settingsButton.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            settingsButton.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            settingsButton.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
    }

    @objc private func openSettings() {
        webView.evaluateJavaScript("openSettingsFromNative()")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        settingsButton.isEnabled = true
        refreshNotificationStatus()
        if let date = pendingNotificationDate {
            pendingNotificationDate = nil
            openAgendaNotification(date: date)
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.name {
        case "theme":
            guard let preference = message.body as? String else { return }
            switch preference {
            case "clair": overrideUserInterfaceStyle = .light
            case "sombre": overrideUserInterfaceStyle = .dark
            default: overrideUserInterfaceStyle = .unspecified
            }
            setNeedsStatusBarAppearanceUpdate()
        case "notifications":
            handleNotificationAction(message.body as? String ?? "enable")
        case "calendarEvents":
            guard let values = message.body as? [[String: Any]],
                  let data = try? JSONSerialization.data(withJSONObject: values),
                  let events = try? JSONDecoder().decode([AgendaEvent].self, from: data) else { return }
            agendaEvents = events
            scheduleAgendaNotifications()
        default:
            return
        }
    }

    private func handleNotificationAction(_ action: String) {
        let center = UNUserNotificationCenter.current()
        switch action {
        case "disable":
            UserDefaults.standard.set(false, forKey: notificationsEnabledKey)
            removeAgendaNotifications()
            refreshNotificationStatus()
        case "settings":
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(url)
        default:
            center.getNotificationSettings { [weak self] settings in
                guard let self else { return }
                if settings.authorizationStatus == .denied {
                    self.refreshNotificationStatus()
                    return
                }
                let enableAndSchedule = {
                    UserDefaults.standard.set(true, forKey: self.notificationsEnabledKey)
                    self.refreshNotificationStatus()
                    self.scheduleAgendaNotifications()
                }
                if settings.authorizationStatus == .notDetermined {
                    center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                        DispatchQueue.main.async {
                            if granted { enableAndSchedule() }
                            else { self.refreshNotificationStatus() }
                        }
                    }
                } else {
                    DispatchQueue.main.async(execute: enableAndSchedule)
                }
            }
        }
    }

    private func refreshNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            guard let self else { return }
            let state: String
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral: state = "authorized"
            case .denied: state = "denied"
            default: state = "unknown"
            }
            let enabled = UserDefaults.standard.bool(forKey: self.notificationsEnabledKey)
            DispatchQueue.main.async {
                self.webView?.evaluateJavaScript("setNotificationStatus('\(state)', \(enabled))")
            }
        }
    }

    private func removeAgendaNotifications() {
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            let ids = requests.map(\.identifier).filter { $0.hasPrefix("agenda.local.") }
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    private func scheduleAgendaNotifications() {
        guard UserDefaults.standard.bool(forKey: notificationsEnabledKey) else {
            removeAgendaNotifications()
            return
        }
        let calendar = Calendar.autoupdatingCurrent
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let today = calendar.startOfDay(for: Date())
        var candidates: [(date: Date, request: UNNotificationRequest)] = []

        for offset in 0...60 {
            guard let occurrenceDay = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let dayKey = formatter.string(from: occurrenceDay)
            let dayParts = calendar.dateComponents([.year, .month, .day], from: occurrenceDay)

            for event in agendaEvents where event.kind == "rem" || event.kind == "ev" {
                guard let startDay = formatter.date(from: event.date),
                      occurs(event, on: dayParts, dayKey: dayKey, startDay: startDay, calendar: calendar),
                      !(event.done ?? []).contains(dayKey) else { continue }

                let parts = (event.time ?? "").split(separator: ":").compactMap { Int($0) }
                let hour = parts.count == 2 ? parts[0] : 9
                let minute = parts.count == 2 ? parts[1] : 0
                var fireParts = dayParts
                fireParts.hour = hour
                fireParts.minute = minute
                guard let plannedDate = calendar.date(from: fireParts) else { continue }
                let fireDate = event.kind == "ev" && parts.count == 2
                    ? plannedDate.addingTimeInterval(-15 * 60)
                    : plannedDate
                guard fireDate > Date() else { continue }

                let content = UNMutableNotificationContent()
                content.title = event.title
                if event.kind == "ev" && parts.count == 2 {
                    content.body = "Événement dans 15 minutes · Agenda"
                } else if parts.count == 2 {
                    content.body = "Rappel prévu aujourd’hui à \(event.time!) · Agenda"
                } else {
                    content.body = event.kind == "rem" ? "Rappel prévu aujourd’hui · Agenda" : "Événement prévu aujourd’hui · Agenda"
                }
                content.sound = .default
                content.userInfo = ["date": dayKey, "eventID": event.id]
                let id = "agenda.local.\(event.id).\(dayKey)"
                let triggerParts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                let request = UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: triggerParts, repeats: false))
                candidates.append((fireDate, request))
            }
        }

        candidates.sort { $0.date < $1.date }
        let requests = Array(candidates.prefix(60).map(\.request))
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let oldIDs = pending.map(\.identifier).filter { $0.hasPrefix("agenda.local.") }
            center.removePendingNotificationRequests(withIdentifiers: oldIDs)
            for request in requests { center.add(request) }
        }
    }

    private func occurs(_ event: AgendaEvent, on day: DateComponents, dayKey: String, startDay: Date, calendar: Calendar) -> Bool {
        guard let occurrence = calendar.date(from: day), occurrence >= calendar.startOfDay(for: startDay) else { return false }
        let start = calendar.dateComponents([.year, .month, .day], from: startDay)
        switch event.rep {
        case "w":
            return (calendar.dateComponents([.day], from: startDay, to: occurrence).day ?? -1) % 7 == 0
        case "m":
            return day.day == start.day
        case "y":
            return day.month == start.month && day.day == start.day
        default:
            return formatterKey(for: occurrence, calendar: calendar) == dayKey
        }
    }

    private func formatterKey(for date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func openAgendaNotification(date: String) {
        webView.evaluateJavaScript("openAgendaDate('\(date)')")
    }

    @objc private func applicationDidBecomeActive() {
        refreshNotificationStatus()
        scheduleAgendaNotifications()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let date = response.notification.request.content.userInfo["date"] as? String
        DispatchQueue.main.async {
            if let date {
                if self.webView?.isLoading == true { self.pendingNotificationDate = date }
                else { self.openAgendaNotification(date: date) }
            } else {
                self.webView?.evaluateJavaScript("show('agenda')")
            }
            completionHandler()
        }
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard navigationAction.targetFrame == nil, let url = navigationAction.request.url else { return nil }
        present(SFSafariViewController(url: url), animated: true)
        return nil
    }
}
