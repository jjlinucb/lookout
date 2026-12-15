import Foundation

/// A rectangle in pixels: x, y from the top left, then width and height.
public struct Box: Equatable, Codable {
    public var x, y, w, h: Int
    public init(_ x: Int, _ y: Int, _ w: Int, _ h: Int) { (self.x, self.y, self.w, self.h) = (x, y, w, h) }

    public func overlaps(_ b: Box) -> Bool {
        x < b.x + b.w && b.x < x + w && y < b.y + b.h && b.y < y + h
    }
}

/// One thing the detector found.
public struct Hit: Equatable {
    public var label: String
    public var score: Float
    public var box: Box
    public init(_ label: String, _ score: Float, _ box: Box = Box(0, 0, 1, 1)) {
        (self.label, self.score, self.box) = (label, score, box)
    }
}

public enum Verdict: String { case exposed, revealing }

/// Decides whether this look's hits count. A part counts at its bar
/// (`partBars`, else its kind's threshold). Explicit flags when a part is
/// strong, when a second part (explicit or revealing) shows in the same look,
/// or after `exposedFramesNeeded` looks in a row. Revealing flags when two
/// different revealing parts show, or after `revealingFramesNeeded` looks in
/// a row. At night both count on fewer looks.
public struct Judge {
    public var settings: Settings
    public private(set) var exposedStreak = 0
    public private(set) var revealingStreak = 0

    public init(_ settings: Settings) { self.settings = settings }

    public mutating func reset() { (exposedStreak, revealingStreak) = (0, 0) }

    func counts(_ h: Hit, _ classes: [String], _ threshold: Float) -> Bool {
        classes.contains(h.label) && h.score >= (settings.partBars[h.label] ?? threshold)
    }

    public mutating func judge(_ hits: [Hit], night: Bool = false) -> (Verdict, [Hit])? {
        let exposed = hits.filter { counts($0, settings.exposedClasses, settings.exposedThreshold) }
        let revealing = hits.filter { counts($0, settings.revealingClasses, settings.revealingThreshold) }
        if !exposed.isEmpty {
            revealingStreak = 0
            exposedStreak += 1
            let strong = exposed.contains { $0.score >= settings.exposedStrongAt }
            let paired = Set((exposed + revealing).map(\.label)).count >= 2
            let needed = night ? 1 : settings.exposedFramesNeeded
            guard strong || paired || exposedStreak >= needed else { return nil }
            exposedStreak = 0
            return (.exposed, exposed + revealing)
        }
        exposedStreak = 0
        guard !revealing.isEmpty else {
            revealingStreak = 0
            return nil
        }
        revealingStreak += 1
        let paired = Set(revealing.map(\.label)).count >= 2
        let needed = night ? settings.nightRevealingFrames : settings.revealingFramesNeeded
        guard paired || revealingStreak >= needed else { return nil }
        revealingStreak = 0
        return (.revealing, revealing)
    }
}

/// Close the tab for this flag, or only cover? Exposed closes; revealing
/// closes only at `closeRevealingAt` or more. `closeTab` off means never.
public func shouldClose(_ verdict: Verdict, _ hits: [Hit], settings: Settings) -> Bool {
    guard settings.closeTab else { return false }
    if verdict == .exposed { return true }
    return (hits.map(\.score).max() ?? 0) >= settings.closeRevealingAt
}

/// True while a skipped app or page is in front.
public func isSkipped(bundleID: String, url: String?, settings: Settings) -> Bool {
    if settings.skipApps.contains(bundleID) { return true }
    guard let url else { return false }
    let page = url.range(of: "://").map { String(url[$0.upperBound...]) } ?? url
    return settings.skipPages.contains { page.hasPrefix($0) }
}

/// Where to send a page listed in `redirectPages`, or nil. "linkedin.com/feed"
/// matches linkedin.com and its subdomains, at /feed and anything under it.
public func redirect(for url: String?, settings: Settings) -> String? {
    guard let url, let u = URL(string: url), let host = u.host?.lowercased() else { return nil }
    for (page, target) in settings.redirectPages.sorted(by: { $0.key < $1.key }) {
        let parts = page.lowercased().split(separator: "/", maxSplits: 1).map(String.init)
        guard let site = parts.first, host == site || host.hasSuffix("." + site) else { continue }
        guard parts.count > 1 else { return target }
        let path = "/" + parts[1]
        if u.path == path || u.path.hasPrefix(path + "/") { return target }
    }
    return nil
}

/// The site's domain (chase.com), never the full address, which can carry
/// account numbers or session tokens.
public func domain(of url: String?) -> String? {
    guard let url, let host = URL(string: url)?.host?.lowercased(), !host.isEmpty else { return nil }
    return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
}
