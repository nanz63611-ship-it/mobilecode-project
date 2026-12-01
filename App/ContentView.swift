import SwiftUI

struct ContentView: View {
    @State private var store = Store()

    var body: some View {
        TabView {
            DealsView()
                .tabItem { Label("限免", systemImage: "tag.fill") }
            TrackedView()
                .tabItem { Label("追踪", systemImage: "chart.line.uptrend.xyaxis") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape.fill") }
        }
        .tint(Theme.accent)
        .environment(store)
    }
}

// MARK: - Deals

struct DealsView: View {
    @Environment(Store.self) private var store
    @State private var filter: String = "all"

    private var deals: [TrackedApp] {
        let list: [TrackedApp] = store.apps.values.filter { app in
            if app.ignored { return false }
            if app.freeDropRegions.isEmpty { return false }
            return filter == "all" || app.freeDropRegions.contains(filter)
        }
        return list.sorted { (a: TrackedApp, b: TrackedApp) -> Bool in
            (a.latestDropDate ?? .distantPast) > (b.latestDropDate ?? .distantPast)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                content
            }
            .navigationTitle("限免雷达")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(store.isRefreshing)
                    .frame(minWidth: 44, minHeight: 44)
                }
            }
            .task {
                if store.apps.isEmpty { await store.refresh() }
            }
            .sensoryFeedback(.success, trigger: store.lastRefresh)
        }
    }

    private var content: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                Picker("地区", selection: $filter) {
                    Text("全部").tag("all")
                    Text("中国区").tag("cn")
                    Text("美国区").tag("us")
                }
                .pickerStyle(.segmented)

                statusLine

                if deals.isEmpty {
                    emptyState
                } else {
                    ForEach(deals) { app in
                        DealCard(app: app)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .animation(.spring(duration: 0.4), value: deals.map { $0.id })
        }
        .refreshable { await store.refresh() }
    }

    private var statusLine: some View {
        HStack(spacing: 6) {
            if store.isRefreshing {
                ProgressView().controlSize(.small)
                Text(store.progress.isEmpty ? "刷新中…" : store.progress)
            } else if let d = store.lastRefresh {
                Image(systemName: "clock")
                Text("上次更新 \(d.formatted(date: .abbreviated, time: .shortened))")
            } else {
                Text("尚未刷新")
            }
            Spacer()
            Text("\(deals.count) 款")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.accent)
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "tag.slash")
                .font(.system(size: 48))
                .foregroundStyle(Theme.gradient)
            Text("暂无付费转免费的应用")
                .font(.headline)
            Text(store.errorMessage ?? "应用会持续记录价格，一旦由付费变为免费就会出现在这里。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Task { await store.refresh() }
            } label: {
                Text("立即刷新")
                    .fontWeight(.semibold)
                    .padding(.horizontal, 24)
                    .frame(minHeight: 44)
                    .background(Theme.gradient)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
            }
            .disabled(store.isRefreshing)
        }
        .padding(.vertical, 60)
        .frame(maxWidth: .infinity)
    }
}

struct DealCard: View {
    @Environment(Store.self) private var store
    let app: TrackedApp

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AppIcon(urlString: app.iconURL, size: 60)
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name)
                        .font(.system(.headline, design: .rounded))
                        .lineLimit(2)
                    Text(app.seller)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            ForEach(app.freeDropRegions, id: \.self) { r in
                regionRow(r)
            }

            HStack(spacing: 10) {
                if let url = app.url(app.freeDropRegions.first ?? "cn") {
                    Link(destination: url) {
                        Label("前往下载", systemImage: "arrow.down.circle.fill")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Theme.gradient)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                            .frame(width: 44, height: 44)
                            .background(Color(.tertiarySystemFill))
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                Button {
                    withAnimation(.spring(duration: 0.4)) { store.setIgnored(app.id, true) }
                } label: {
                    Image(systemName: "eye.slash")
                        .frame(width: 44, height: 44)
                        .background(Color(.tertiarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    private func regionRow(_ r: String) -> some View {
        HStack(spacing: 8) {
            Text(regionName(r))
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.accent.opacity(0.15))
                .foregroundStyle(Theme.accent)
                .clipShape(Capsule())
            if let old = app.previousPaid(r) {
                Text(old.text)
                    .strikethrough()
                    .foregroundStyle(.secondary)
                Image(systemName: "arrow.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("免费")
                .fontWeight(.bold)
                .foregroundStyle(Theme.warm)
            Spacer()
            if let d = app.dropDate(r) {
                Text(d.formatted(.relative(presentation: .named)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
    }
}

struct AppIcon: View {
    let urlString: String
    let size: CGFloat

    var body: some View {
        AsyncImage(url: URL(string: urlString)) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Color(.tertiarySystemFill)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
    }
}

// MARK: - Tracked

struct TrackedView: View {
    @Environment(Store.self) private var store
    @State private var query: String = ""

    private var list: [TrackedApp] {
        let all: [TrackedApp] = Array(store.apps.values)
        let filtered: [TrackedApp] = query.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(query) }
        return filtered.sorted { $0.name < $1.name }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.apps.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.system(size: 44))
                            .foregroundStyle(Theme.gradient)
                        Text("还没有追踪任何应用")
                            .font(.headline)
                        Text("回到“限免”页刷新即可开始记录")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    List(list) { app in
                        NavigationLink {
                            HistoryView(app: app)
                        } label: {
                            TrackedRow(app: app)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("价格追踪")
            .searchable(text: $query, prompt: "搜索应用")
        }
    }
}

struct TrackedRow: View {
    let app: TrackedApp

    var body: some View {
        HStack(spacing: 12) {
            AppIcon(urlString: app.iconURL, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                HStack(spacing: 8) {
                    ForEach(["cn", "us"], id: \.self) { r in
                        if let p = app.latest(r) {
                            Text("\(r == "cn" ? "CN" : "US") \(p.text)")
                                .font(.caption)
                                .foregroundStyle(p.price == 0 ? Theme.warm : .secondary)
                        }
                    }
                }
            }
            Spacer()
            if app.ignored {
                Image(systemName: "eye.slash").foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 44)
    }
}

struct HistoryView: View {
    @Environment(Store.self) private var store
    let app: TrackedApp

    private var current: TrackedApp { store.apps[app.id] ?? app }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    AppIcon(urlString: current.iconURL, size: 56)
                    VStack(alignment: .leading) {
                        Text(current.name).font(.headline)
                        Text(current.seller).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let url = current.url("cn") {
                    Link(destination: url) {
                        Label("在 App Store 打开", systemImage: "arrow.up.forward.app")
                    }
                }
                Toggle("隐藏此应用的限免提醒", isOn: Binding<Bool>(
                    get: { current.ignored },
                    set: { store.setIgnored(app.id, $0) }
                ))
            }
            ForEach(["cn", "us"], id: \.self) { r in
                Section(regionName(r)) {
                    let pts: [PricePoint] = (current.prices[r] ?? []).reversed()
                    if pts.isEmpty {
                        Text("该地区暂无数据").foregroundStyle(.secondary)
                    } else {
                        ForEach(pts, id: \.self) { p in
                            HStack {
                                Text(p.text)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(p.price == 0 ? Theme.warm : .primary)
                                Spacer()
                                Text(p.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("价格历史")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Settings

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var confirmClear = false

    private var ignoredCount: Int {
        store.apps.values.filter { $0.ignored }.count
    }

    var body: some View {
        NavigationStack {
            List {
                Section("数据") {
                    LabeledContent("已追踪应用", value: "\(store.apps.count)")
                    LabeledContent("已隐藏", value: "\(ignoredCount)")
                    Button("恢复所有已隐藏") { store.restoreAllIgnored() }
                        .disabled(ignoredCount == 0)
                    Button("清空全部记录", role: .destructive) { confirmClear = true }
                }
                Section("说明") {
                    Text("数据来自 App Store 公开榜单与查询接口，监控中国区与美国区。每款应用以 App ID 唯一记录，同一应用在两区同时限免时只显示一张卡片。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("应用会被持续追踪：仅当本地记录到“付费 → 免费”的变化才会算作限免，因此需要多次刷新积累价格历史。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .confirmationDialog("确定清空所有价格记录？", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("清空", role: .destructive) { store.clearAll() }
            }
        }
    }
}
