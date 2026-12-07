import SwiftUI

struct RootView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var chrome: PanelChrome

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            if !chrome.collapsed {
                if !model.showSettings {
                    tabBar
                }
                if let loadError = model.loadError {
                    Banner(
                        title: "没有改动 tasks.json",
                        detail: loadError
                    )
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                } else {
                    Divider().opacity(0.35)
                }

                Group {
                    if model.showSettings {
                        SettingsView(model: model)
                    } else {
                        switch model.tab {
                        case .tasks:
                            TasksView(model: model)
                        case .calendar:
                            MonthView(model: model)
                        case .plan:
                            DayPlanView(model: model)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                footer
            }
        }
        .frame(minWidth: 200, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(Theme.ink)
        .background(
            ZStack {
                Theme.paper
                LinearGradient(
                    colors: [Color.white.opacity(0.55), Color.clear],
                    startPoint: .top,
                    endPoint: .center
                )
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .overlay(alignment: .bottomTrailing) {
            if !chrome.collapsed {
                ResizeGrip()
                    .frame(width: 16, height: 16)
                    .padding(3)
                    .help("拖动这里调整大小")
            }
        }
        .overlay(alignment: .topLeading) {
            WindowDragArea()
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .padding(.trailing, 116)
        }
    }

    private var titleBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.tertiary)
                Image(systemName: "checklist")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tint)
                Text("Will Do It")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
                Text("\(model.incompleteCount)")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
            }
            .allowsHitTesting(false)

            Spacer(minLength: 8)

            titleButton(chrome.collapsed ? "chevron.down" : "chevron.up", help: chrome.collapsed ? "展开" : "收起") {
                chrome.toggleCollapsed()
            }
            titleButton("gearshape", help: "设置") {
                if chrome.collapsed { chrome.toggleCollapsed() }
                model.showSettings.toggle()
            }
            titleButton("xmark", help: "隐藏（⌥X 召回）") {
                chrome.hide()
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 46)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            Spacer(minLength: 0)
            ForEach(AppTab.allCases) { tab in
                Button {
                    model.tab = tab
                } label: {
                    Text(tab.title)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(model.tab == tab ? Color.accentColor.opacity(0.15) : Color.clear)
                        )
                        .foregroundStyle(model.tab == tab ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 4)
    }

    private var footer: some View {
        HStack {
            Text("⌥X 显示 / 隐藏")
                .font(.system(size: 10))
                .foregroundStyle(Theme.tertiary)
            Spacer()
            Text("拖动任务可手动分类，优先于时间规则")
                .font(.system(size: 10))
                .foregroundStyle(Theme.tertiary)
        }
        .padding(.horizontal, 14)
        .frame(height: 24)
    }

    private func titleButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.secondary)
        .help(help)
    }
}
