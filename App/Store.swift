import Foundation
import Observation

@Observable
@MainActor
final class Store {
    var apps: [Int: TrackedApp] = [:]
    var isRefreshing = false
    var lastRefresh: Date?
    var errorMessage: String?
    var progress: String = ""

    let regions: [String] = ["cn", "us"]

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("tracked_apps.json")
    }

    init() {
        load()
        lastRefresh = UserDefaults.standard.object(forKey: "lastRefresh") as? Date
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        if let list = try? decoder.decode([TrackedApp].self, from: data) {
            var dict: [Int: TrackedApp] = [:]
            for a in list { dict[a.id] = a }   // 以 trackId 去重
            apps = dict
        }
    }

    private func save() {
        let list: [TrackedApp] = Array(apps.values)
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    // MARK: Actions

    func setIgnored(_ id: Int, _ value: Bool) {
        apps[id]?.ignored = value
        save()
    }

    func restoreAllIgnored() {
        for key in apps.keys { apps[key]?.ignored = false }
        save()
    }

    func clearAll() {
        apps = [:]
        save()
    }

    // MARK: Networking

    func refresh() async {
        if isRefreshing { return }
        isRefreshing = true
        errorMessage = nil
        defer {
            isRefreshing = false
            progress = ""
        }

        var ids: Set<Int> = Set(apps.keys)
        for r in regions {
            progress = "获取\(regionName(r))付费榜…"
            do {
                let list = try await fetchTopPaid(region: r)
                ids.formUnion(list)
            } catch {
                errorMessage = "\(regionName(r))榜单获取失败，仅更新已追踪应用"
            }
        }

        let all: [Int] = Array(ids).sorted()
        let chunkSize = 150
        var start = 0
        while start < all.count {
            let end = min(start + chunkSize, all.count)
            let chunk = Array(all[start..<end])
            for r in regions {
                progress = "查询价格 \(end)/\(all.count)（\(regionName(r))）"
                do {
                    let items = try await lookup(ids: chunk, region: r)
                    apply(items, region: r)
                } catch {
                    errorMessage = "部分价格查询失败，请稍后重试"
                }
            }
            start = end
        }

        lastRefresh = Date()
        UserDefaults.standard.set(lastRefresh, forKey: "lastRefresh")
        save()
    }

    private func fetchTopPaid(region: String) async throws -> [Int] {
        let urlString = "https://rss.applemarketingtools.com/api/v2/\(region)/apps/top-paid/100/apps.json"
        guard let url = URL(string: urlString) else { return [] }
        let (data, _) = try await URLSession.shared.data(from: url)
        let resp = try JSONDecoder().decode(FeedResponse.self, from: data)
        return resp.feed.results.compactMap { Int($0.id) }
    }

    private func lookup(ids: [Int], region: String) async throws -> [LookupItem] {
        let idString = ids.map { String($0) }.joined(separator: ",")
        let urlString = "https://itunes.apple.com/lookup?id=\(idString)&country=\(region)&entity=software"
        guard let url = URL(string: urlString) else { return [] }
        let (data, _) = try await URLSession.shared.data(from: url)
        let resp = try JSONDecoder().decode(LookupResponse.self, from: data)
        return resp.results
    }

    private func apply(_ items: [LookupItem], region: String) {
        let now = Date()
        for item in items {
            var app: TrackedApp = apps[item.trackId] ?? TrackedApp(
                id: item.trackId,
                name: item.trackName ?? "未知应用",
                iconURL: item.artworkUrl100 ?? "",
                seller: item.sellerName ?? ""
            )
            if let n = item.trackName, region == "cn" || app.name.isEmpty || app.prices.isEmpty { app.name = n }
            if let i = item.artworkUrl100 { app.iconURL = i }
            if let s = item.sellerName { app.seller = s }
            if let u = item.trackViewUrl { app.storeURLs[region] = u }
            if let price = item.price {
                var pts: [PricePoint] = app.prices[region] ?? []
                if pts.last?.price != price {
                    pts.append(PricePoint(date: now, price: price, currency: item.currency ?? (region == "cn" ? "CNY" : "USD")))
                    app.prices[region] = pts
                }
            }
            apps[item.trackId] = app
        }
    }
}
