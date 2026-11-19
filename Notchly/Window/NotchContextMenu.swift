import AppKit

/// 노치를 우클릭하면 뜨는 메뉴. 모든 항목에 아이콘을 달아 글자 위치를 맞춘다.
@MainActor
enum NotchContextMenu {
    static func make(model: AppModel) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        for tab in model.visibleTabs {
            let item = ActionMenuItem(title: tab.title, symbol: tab.symbol) {
                model.open(tab: tab)
            }
            item.state = model.state == .open && model.tab == tab ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        menu.addItem(ActionMenuItem(title: "설정…", symbol: "gearshape", key: ",") {
            model.close()
            SettingsWindowController.shared.show()
        })

        let login = ActionMenuItem(title: "로그인 시 실행", symbol: "person.crop.circle.badge.checkmark") {
            LaunchAtLogin.set(!LaunchAtLogin.isEnabled)
        }
        login.state = LaunchAtLogin.isEnabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())

        menu.addItem(ActionMenuItem(title: "Notchly 종료", symbol: "power", key: "q") {
            NSApp.terminate(nil)
        })
        return menu
    }
}

/// 클로저로 동작을 지정하는 메뉴 항목.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, symbol: String, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(runHandler), keyEquivalent: key)
        target = self
        image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func runHandler() { handler() }
}
