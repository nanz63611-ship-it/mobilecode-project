import Foundation

struct PricePoint: Codable, Hashable {
    var date: Date
    var price: Double
    var currency: String

    var text: String {
        if price == 0 { return "免费" }
        return price.formatted(.currency(code: currency))
    }
}

struct TrackedApp: Codable, Identifiable, Hashable {
    var id: Int
    var name: String
    var iconURL: String
    var seller: String
    var storeURLs: [String: String] = [:]
    var prices: [String: [PricePoint]] = [:]
    var ignored: Bool = false

    func latest(_ region: String) -> PricePoint? {
        prices[region]?.last
    }

    /// 最近一次由付费变为免费的时间（该区当前免费且此前付费）
    func dropDate(_ region: String) -> Date? {
        guard let pts = prices[region], pts.count >= 2, let last = pts.last, last.price == 0 else { return nil }
        let hadPaid: Bool = pts.dropLast().contains { $0.price > 0 }
        return hadPaid ? last.date : nil
    }

    /// 变免费前的最后一个付费价格
    func previousPaid(_ region: String) -> PricePoint? {
        guard let pts = prices[region] else { return nil }
        return pts.last { $0.price > 0 }
    }

    var freeDropRegions: [String] {
        ["cn", "us"].filter { dropDate($0) != nil }
    }

    var latestDropDate: Date? {
        freeDropRegions.compactMap { dropDate($0) }.max()
    }

    func url(_ region: String) -> URL? {
        if let s = storeURLs[region], let u = URL(string: s) { return u }
        if let s = storeURLs.values.first, let u = URL(string: s) { return u }
        return nil
    }
}

struct LookupResponse: Decodable {
    let results: [LookupItem]
}

struct LookupItem: Decodable {
    let trackId: Int
    let trackName: String?
    let artworkUrl100: String?
    let sellerName: String?
    let price: Double?
    let currency: String?
    let trackViewUrl: String?
}

struct FeedResponse: Decodable {
    struct Feed: Decodable {
        let results: [Entry]
    }
    struct Entry: Decodable {
        let id: String
    }
    let feed: Feed
}
