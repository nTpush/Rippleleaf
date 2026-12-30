import SwiftUI

enum Route: Hashable {
    case articleList
    case reader(Int)
    case planReader(ReadingPlan)
    case search
    case vocabList
    case vocabFilter
    case review
    case favorites
    case journals
    case translations
    case history
    case settings
}

struct MainTabView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        VStack(spacing: 0) {
            // 四个 Tab 常驻但只显示当前页，保留各自导航栈状态；
            // 系统 tabItem 无法稳定渲染自定义贴纸，因此底部栏完全自绘。
            ZStack {
                tabPage(index: 0) { TodayView() }
                tabPage(index: 1) { ArticleListView() }
                tabPage(index: 2) { VocabListView() }
                tabPage(index: 3) { MyView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            JournalTabBar(selected: $app.selectedTab, badge: app.tabBadge)
        }
        .overlay(alignment: .bottom) {
            feedbackBanner
                .padding(.horizontal, 16)
                .padding(.bottom, 82)
        }
    }

    @ViewBuilder
    private func tabPage<Content: View>(index: Int,
                                        @ViewBuilder content: () -> Content) -> some View {
        JournalNavigationStack(root: content)
            .opacity(app.selectedTab == index ? 1 : 0)
            .allowsHitTesting(app.selectedTab == index)
            .accessibilityHidden(app.selectedTab != index)
    }

    @ViewBuilder
    private var feedbackBanner: some View {
        if let undo = app.undoVocab {
            Button { app.performUndoRemove() } label: {
                Label("已移除 \(undo.surface) · 撤销", systemImage: "arrow.uturn.backward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.horizontal, 14)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let toast = app.toast {
            Text(toast)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 14)
                .background(Theme.ink.opacity(0.92), in: RoundedRectangle(cornerRadius: 14))
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }
}

/// 每个 Tab 持有独立导航栈，避免系统 TabView 与单一外层导航栈互相争抢布局。
private struct JournalNavigationStack<Root: View>: View {
    @State private var path = NavigationPath()
    @ViewBuilder let root: Root

    init(@ViewBuilder root: () -> Root) {
        self.root = root()
    }

    var body: some View {
        NavigationStack(path: $path) {
            root
                .environment(\.navigationPath, $path)
                .navigationDestination(for: Route.self) { route in
                    destination(route)
                        .environment(\.navigationPath, $path)
                }
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .articleList: ArticleListView()
        case .reader(let id): ReaderView(articleID: id, allowedParts: [id: 0...0])
        case .planReader(let plan): ReaderView(plan: plan)
        case .search: SearchView()
        case .vocabList: VocabListView()
        case .vocabFilter: VocabFilterView()
        case .review: ReviewView()
        case .favorites: FavoritesView()
        case .journals: JournalCollectionView()
        case .translations: MyTranslationsView()
        case .history: ReadHistoryView()
        case .settings: SettingsView()
        }
    }
}

/// 手绘贴纸底栏：明确尺寸与点击区，选中全彩放大、未选中半透明。
private struct JournalTabBar: View {
    @Binding var selected: Int
    let badge: Int
    private let titles = ["今日", "练习", "生词", "我的"]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { index in
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { selected = index }
                } label: {
                    TabSticker(name: DecorPools.tabIcons[index],
                               title: titles[index],
                               selected: selected == index,
                               badge: index == 2 ? badge : 0)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected == index ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 2)
        .background(Theme.paper)
        .overlay(alignment: .top) { WobblyDivider() }
        .background(Theme.paper.ignoresSafeArea(edges: .bottom))
    }
}

private struct TabSticker: View {
    @EnvironmentObject private var app: AppState
    let name: String
    let title: String
    let selected: Bool
    var badge: Int = 0

    var body: some View {
        VStack(spacing: 2) {
            Group {
                if let image = app.decor.image(name) {
                    Image(uiImage: image)
                        .resizable()
                        .renderingMode(.original)
                        .scaledToFit()
                } else {
                    Image(systemName: "star")
                        .foregroundStyle(Theme.accent)
                }
            }
            .frame(width: 30, height: 30)
            .scaleEffect(selected ? 1.08 : 0.94)
            .opacity(selected ? 1 : 0.5)
            .overlay(alignment: .topTrailing) {
                if badge > 0 {
                    Text("\(min(badge, 99))")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Theme.accent, in: Capsule())
                        .offset(x: 12, y: -6)
                }
            }
            Text(title)
                .font(.caption2.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? Theme.accent : Theme.sub)
        }
        .accessibilityLabel(title)
    }
}

private struct NavigationPathKey: EnvironmentKey {
    static let defaultValue: Binding<NavigationPath> = .constant(NavigationPath())
}

extension EnvironmentValues {
    var navigationPath: Binding<NavigationPath> {
        get { self[NavigationPathKey.self] }
        set { self[NavigationPathKey.self] = newValue }
    }
}
