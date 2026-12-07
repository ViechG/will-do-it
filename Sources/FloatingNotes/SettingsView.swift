import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            settings
        }
        .background(Theme.paper)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("设置")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Button("完成") { model.showSettings = false }
                    .keyboardShortcut(.cancelAction)
            }

            VStack(alignment: .leading, spacing: 4) {
                Toggle("登录时启动", isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                ))
                Text("默认关闭。打开后，这个预览版会在你登录时启动。系统可能会再问一次。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let error = model.launchAtLoginError {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.urgent)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Toggle("读取全部日历", isOn: Binding(
                    get: { model.readAllCalendars },
                    set: { model.setReadAll($0) }
                ))
                Text("关闭时，只读取名称里带有飞书、Lark 或 CalDAV 的日历。不会把改动写回去。")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            CalendarStatus(model: model)

            if !model.matchedCalendarNames.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("这次读到的日历")
                        .font(.system(size: 12, weight: .semibold))
                    Text(model.matchedCalendarNames.joined(separator: "、"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let synced = model.lastSync {
                Text("上次同步 \(DueFormat.string(synced, now: model.now))")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }

            if let notificationError = model.notificationError {
                Text(notificationError)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.urgent)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("快捷键 ⌥X 显示或隐藏面板。到期前 30、15、5 分钟会在本地提醒。")
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)

        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
