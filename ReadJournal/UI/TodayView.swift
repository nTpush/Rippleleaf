import SwiftUI

struct TodayView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.navigationPath) private var navPath
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var journalInput: JournalPreviewInput?
    @State private var journalBreathe = false
    @State private var journalWiggle = false
    @State private var journalTapPulse = false
    @State private var stampPress = false
    @State private var seenReadCount = -1

    private var dateText: String {
        let components = LocalDay.calendar.dateComponents([.month, .day, .weekday], from: Date())
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let weekday = weekdays[max(0, min(6, (components.weekday ?? 1) - 1))]
        return "\(components.month ?? 0)月\(components.day ?? 0)日 · \(weekday)"
    }

    private var dueCount: Int { app.store.dueWords().count }
    private var plans: [ReadingPlan] {
        ReadingPlanEngine.plans(db: app.offline, dayKey: app.dayKey,
                                manualOffset: app.store.intSetting("manual_offset"))
    }
    private var planGroups: [(kind: ReadingPlan.Kind, title: String, subtitle: String, plans: [ReadingPlan])] {
        ReadingPlanEngine.grouped(plans, dayKey: app.dayKey)
    }
    private let planStyles: [Theme.CardStyle] = [.sticky, .stickyMint, .lav, .cream]

    private func planSticker(_ plan: ReadingPlan) -> String? {
        app.decor.pick(pool: DecorPools.rotationObjects,
                       slot: "plan_obj_\(plan.kind.rawValue)_\(plan.id)", pageID: "today")
    }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 18) {
                // 左侧「今日 + 主题句 + 日期 + 卷首语」，右侧一枚静态手帐印章。
                // 印章只在完成练段或点击时轻盖一次，不做常驻循环动画。
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .lastTextBaseline, spacing: 10) {
                            Text("今日")
                                .font(.largeTitle.weight(.bold))
                                .foregroundStyle(Theme.ink)
                            Text(JournalIdea.motto)
                                .font(.system(.subheadline, design: .serif).weight(.semibold))
                                .foregroundStyle(Theme.accent)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .padding(.bottom, 3)
                            Spacer(minLength: 0)
                        }
                        JournalSectionTitle(dateText)
                        Text(JournalIdea.homeNote)
                            .font(.footnote)
                            .foregroundStyle(Theme.sub)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    todayStamp
                }
                .onAppear {
                    if seenReadCount < 0 { seenReadCount = app.store.todayReadCount() }
                }
                .onChange(of: app.todayVersion) { _ in
                    let current = app.store.todayReadCount()
                    if current > seenReadCount {
                        seenReadCount = current
                        triggerStamp()
                    }
                }

                reviewHero

                VStack(alignment: .leading, spacing: 14) {
                    JournalSectionTitle("今日自译练习", sectionID: "today_plans")
                    ForEach(Array(planGroups.enumerated()), id: \.offset) { gIndex, group in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                TagChip(group.title, tone: group.kind == .instant ? .peach
                                        : (group.kind == .today ? .mint
                                           : (group.kind == .day3 ? .lav : .butter)))
                                Text(group.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(Theme.sub)
                                Spacer(minLength: 0)
                                if group.kind == .instant {
                                    Button {
                                        app.shuffleInstantGroup()
                                    } label: {
                                        Text("换一换")
                                            .font(.caption.weight(.medium))
                                            .foregroundStyle(Theme.accent)
                                            .frame(minHeight: 44)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            ForEach(Array(group.plans.enumerated()), id: \.element.id) { pIndex, plan in
                                planCard(plan, style: planStyles[(gIndex + pIndex) % planStyles.count],
                                         seed: 300 + gIndex * 97 + pIndex * 17, sticker: planSticker(plan))
                            }
                        }
                    }
                }

            }
        }
        // 页头由「今日 + 主题句」自绘，导航栏留空标题避免重复，保留搜索入口。
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                JournalIconButton(systemName: "magnifyingglass", label: "搜索练段") {
                    navPath.wrappedValue.append(Route.search)
                }
            }
        }
        .sheet(item: $journalInput) { input in
            JournalPreviewSheet(input: input)
                .environmentObject(app)
        }
    }

    private var reviewHero: some View {
        HandDrawnCard(style: .peach, seed: 101) {
            VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 12) {
                        reviewText
                        journalButton
                        heroMascotButton(width: 72)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        heroMascotButton(width: 64)
                        reviewText
                        journalButton
                    }
                }
                // 主按钮同时看「待复习词」与「今日是否已写过自译」，避免没练就显示「今日已完成」。
                let practicedToday = app.store.todayFirstReadArticleID() != nil
                let heroTitle = dueCount > 0 ? "开始今日复习"
                    : (practicedToday ? "今日已完成 · 练段新段落" : "开始今日自译 · 挑一段新段落")
                PrimaryButton(heroTitle,
                              sticker: dueCount > 0 ? "stickers/star_smile" : "stickers/book_open_yellow") {
                    navPath.wrappedValue.append(dueCount > 0 ? Route.review : Route.articleList)
                }
            }
        }
    }

    /// 「今日手帐」按钮：贴纸轻晃 + 柔光呼吸，点按轻弹后弹出小手帐预览。
    /// 今天还没有已读练段时保持可点但置灰，点击给出引导提示。
    private var journalButton: some View {
        let hasFirst = app.store.todayFirstReadArticleID() != nil
        let glow = hasFirst ? (journalBreathe ? 0.32 : 0.05) : (journalBreathe ? 0.10 : 0.0)
        return Button {
            pressJournalButton()
        } label: {
            VStack(spacing: 3) {
                DecorSticker(name: "stickers/sparkle_card", width: 22,
                             rotation: journalWiggle ? 9 : -9)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 1.35).repeatForever(autoreverses: true),
                               value: journalWiggle)
                Text("今日手帐")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(hasFirst ? Theme.accent : Theme.sub)
            }
            .frame(width: 64, height: 56)
            .background(hasFirst ? Theme.soft : Color.white.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Theme.butter.opacity(glow))
                    .allowsHitTesting(false)
            )
            .overlay(RoundedRectangle(cornerRadius: 10)
                .stroke(hasFirst ? Theme.stroke.opacity(0.85) : Theme.line, lineWidth: 1))
            .shadow(color: Theme.butter.opacity(hasFirst ? glow * 1.5 : 0),
                    radius: journalBreathe && hasFirst ? 10 : 3,
                    y: journalBreathe && hasFirst ? 2 : 0)
            .scaleEffect(journalTapPulse ? 0.92 : 1)
            .animation(reduceMotion ? nil : .easeInOut(duration: 2.1).repeatForever(autoreverses: true),
                       value: journalBreathe)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.55),
                       value: journalTapPulse)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("生成今日手帐")
        .onAppear {
            guard !reduceMotion else { return }
            journalBreathe = true
            journalWiggle = true
        }
    }

    private func pressJournalButton() {
        guard !reduceMotion else {
            openJournalPreview()
            return
        }
        withAnimation(.spring(response: 0.22, dampingFraction: 0.55)) {
            journalTapPulse = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.7)) {
                journalTapPulse = false
            }
            openJournalPreview()
        }
    }

    private func openJournalPreview() {
        if let articleID = app.store.todayFirstReadArticleID() {
            let match = plans.first { $0.articleID == articleID }
            journalInput = JournalPreviewInput(articleID: articleID,
                                               dateKey: LocalDay.key(),
                                               allowedParts: match?.allowedParts)
        } else {
            app.showToast("先完成今天的第一段练习吧")
        }
    }

    private func heroMascotButton(width: CGFloat) -> some View {
        Button { app.bumpDecor(for: "today_hero") } label: {
            DecorSticker(
                name: app.decor.pick(pool: DecorPools.heroMascots,
                                     slot: "hero_mascot", pageID: "today"),
                width: width,
                rotation: 3
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("换一张今日贴纸")
    }

    private var reviewText: some View {
        VStack(alignment: .leading, spacing: 7) {
            TagChip(dueCount > 0 ? "今日待复习" : "今日复习", tone: .peach)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(dueCount)")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Theme.ink)
                Text("个词到期")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
            }
            Text("按 1 / 3 / 7 / 15 / 30 天安排")
                .font(.caption)
                .foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .layoutPriority(1)
    }

    private func planCard(_ plan: ReadingPlan, style: Theme.CardStyle,
                          seed: Int, sticker: String?) -> some View {
        Button { navPath.wrappedValue.append(Route.planReader(plan)) } label: {
            HandDrawnCard(style: style, seed: seed) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        // 分组标题已显示计划名，卡片不再重复 TagChip，只保留当日份额说明。
                        Text(plan.detail)
                            .font(.caption)
                            .foregroundStyle(Theme.sub)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        // 首段英文前 6 词，超出用省略号，让首页一眼看到今天练什么。
                        Text(plan.preview)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .lineLimit(2)
                        Text(plan.articleTitle)
                            .font(.caption2)
                            .foregroundStyle(Theme.sub)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                    DecorSticker(name: sticker, width: 34, rotation: -4)
                }
                .frame(minHeight: 44)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(plan.title)：\(plan.detail)，\(plan.articleTitle)")
    }

    /// 页头右上「今日印章」：静态手帐邮戳，记录使用天数与今日已练段数。
    /// 完成新练段或点击时才轻盖一次，不做常驻循环动画。
    private var todayStamp: some View {
        let day = app.store.usageDayNumber()
        let read = app.store.todayReadCount()
        return Button {
            triggerStamp()
            app.showToast("第 \(day) 天 · \(read > 0 ? "今天已练 \(read) 段" : "今天还没练，挑一段吧")")
        } label: {
            ZStack {
                Circle()
                    .fill(Theme.soft.opacity(read > 0 ? 0.95 : 0.55))
                Circle()
                    .stroke(Theme.accent.opacity(read > 0 ? 0.6 : 0.3),
                            style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                Circle()
                    .stroke(Theme.accent.opacity(0.22), lineWidth: 1)
                    .padding(5)
                VStack(spacing: 2) {
                    DecorSticker(name: "flowers/flower_pink_blossom", width: 15)
                    Text("第 \(day) 天")
                        .font(.system(.caption2, design: .serif).weight(.bold))
                        .foregroundStyle(Theme.accent)
                    Text(read > 0 ? "已练 \(read) 段" : "今日待练")
                        .font(.caption2)
                        .foregroundStyle(read > 0 ? Theme.ink : Theme.sub)
                }
                if read > 0 {
                    DecorSticker(name: "stickers/star_smile", width: 16)
                        .offset(x: 29, y: 29)
                        .scaleEffect(stampPress ? 1.18 : 1)
                }
            }
            .frame(width: 78, height: 78)
            .rotationEffect(.degrees(-8))
            .scaleEffect(stampPress ? 1.12 : 1)
            .shadow(color: Theme.accent.opacity(stampPress ? 0.22 : 0.05),
                    radius: stampPress ? 10 : 3, y: 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("第 \(day) 天，\(read > 0 ? "今天已练 \(read) 段" : "今日待练")")
    }

    /// 一次性「盖章」反馈：只在有真实动作时轻压回弹，随后静止。
    private func triggerStamp() {
        guard !reduceMotion else { return }
        withAnimation(.spring(response: 0.28, dampingFraction: 0.5)) {
            stampPress = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.65)) {
                stampPress = false
            }
        }
    }

}
