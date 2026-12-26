import Foundation

/// What Lookout checks for and how it reacts. Every value has a default; a
/// `settings.json` in Lookout's support folder can override any of them.
public struct Settings: Codable, Equatable {
    /// Seconds between looks. Kept light: about 2% of one core.
    public var intervalSeconds = 1.0
    /// Explicit nudity. A part counts at `exposedThreshold` (or its own bar in
    /// `partBars`), and flags when it is strong, paired with a second part in
    /// the same look, or still there `exposedFramesNeeded` looks in a row.
    /// One misread frame of a jersey or a hand passes; a picture held on
    /// screen does not.
    public var exposedClasses = ["FEMALE_BREAST_EXPOSED", "FEMALE_GENITALIA_EXPOSED",
                                 "MALE_GENITALIA_EXPOSED", "BUTTOCKS_EXPOSED", "ANUS_EXPOSED"]
    public var exposedThreshold: Float = 0.40
    /// An explicit part this strong flags on its own, at once.
    public var exposedStrongAt: Float = 0.65
    public var exposedFramesNeeded = 2
    /// A bar for one part, in place of its kind's threshold:
    /// {"BUTTOCKS_EXPOSED": 0.5, "FEMALE_BREAST_COVERED": 0.6}.
    /// The scene model's bar is here by default; a file's `part_bars` adds to
    /// or replaces these one part at a time.
    public var partBars: [String: Float] = [sceneRevealing: 0.9]
    /// With a scene model installed, a revealing body part counts only when
    /// the scene share for the same look is this much or more. 0 turns it off.
    public var sceneBacking: Float = 0.3
    /// A flag from the scene alone closes the tab at this share or more, else only covers.
    public var closeSceneAt: Float = 0.9
    /// Revealing: lingerie, swimsuits, suggestive poses. Needs several frames
    /// in a row so a single misread doesn't close a tab, unless two different
    /// revealing parts show in the same look (a bra and a bare belly).
    public var revealingClasses = ["FEMALE_BREAST_COVERED", "FEMALE_GENITALIA_COVERED",
                                   "BUTTOCKS_COVERED", "ANUS_COVERED", "BELLY_EXPOSED", sceneRevealing]
    public var revealingThreshold: Float = 0.55
    public var revealingFramesNeeded = 2
    /// How long the cover stays up if nobody presses a button.
    public var coverSeconds = 3.0
    /// Close the browser tab (or hide the app) after a flag. Off: cover only.
    public var closeTab = true
    /// Explicit nudity always closes. A revealing image only covers, unless
    /// it scores this much or more, so a beach photo doesn't cost a tab.
    public var closeRevealingAt: Float = 0.65
    /// "Wrong flag" on the cover pauses checking this long. Each pause is logged.
    public var pauseMinutes = 10.0
    /// Not checked while in front. Apps by bundle ID; pages by address start,
    /// matched in memory and never logged.
    public var skipApps = ["com.microsoft.Word"]
    public var skipPages = ["docs.google.com/spreadsheets"]
    /// Pages to leave for another, even when a site opens them without a new
    /// load: "linkedin.com/feed" -> "https://www.linkedin.com/messaging/".
    /// Chrome-like browsers and Safari. Off by default.
    public var redirectPages: [String: String] = [:]
    /// A nightly curfew screen that only the working-late pass lifts. Off
    /// unless set: {"start": "22:00", "end": "07:00", ...}.
    public var curfew: Curfew?
    /// Revealing images count on the first frame during the curfew hours.
    public var nightRevealingFrames = 1

    public init() {}

    enum CodingKeys: String, CodingKey {
        case intervalSeconds = "interval_seconds", exposedClasses = "exposed_classes",
             exposedThreshold = "exposed_threshold", revealingClasses = "revealing_classes",
             revealingThreshold = "revealing_threshold", revealingFramesNeeded = "revealing_frames_needed",
             coverSeconds = "cover_seconds", closeTab = "close_tab", pauseMinutes = "pause_minutes",
             skipApps = "skip_apps", skipPages = "skip_pages", redirectPages = "redirect_pages",
             closeRevealingAt = "close_revealing_at", curfew, nightRevealingFrames = "night_revealing_frames",
             exposedStrongAt = "exposed_strong_at", exposedFramesNeeded = "exposed_frames_needed", partBars = "part_bars", closeSceneAt = "close_scene_at", sceneBacking = "scene_backing"
    }

    /// Any key left out of the file keeps its default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        intervalSeconds = try c.decodeIfPresent(Double.self, forKey: .intervalSeconds) ?? d.intervalSeconds
        exposedClasses = try c.decodeIfPresent([String].self, forKey: .exposedClasses) ?? d.exposedClasses
        exposedThreshold = try c.decodeIfPresent(Float.self, forKey: .exposedThreshold) ?? d.exposedThreshold
        revealingClasses = try c.decodeIfPresent([String].self, forKey: .revealingClasses) ?? d.revealingClasses
        revealingThreshold = try c.decodeIfPresent(Float.self, forKey: .revealingThreshold) ?? d.revealingThreshold
        revealingFramesNeeded = try c.decodeIfPresent(Int.self, forKey: .revealingFramesNeeded) ?? d.revealingFramesNeeded
        coverSeconds = try c.decodeIfPresent(Double.self, forKey: .coverSeconds) ?? d.coverSeconds
        closeTab = try c.decodeIfPresent(Bool.self, forKey: .closeTab) ?? d.closeTab
        pauseMinutes = try c.decodeIfPresent(Double.self, forKey: .pauseMinutes) ?? d.pauseMinutes
        skipApps = try c.decodeIfPresent([String].self, forKey: .skipApps) ?? d.skipApps
        skipPages = try c.decodeIfPresent([String].self, forKey: .skipPages) ?? d.skipPages
        redirectPages = try c.decodeIfPresent([String: String].self, forKey: .redirectPages) ?? d.redirectPages
        closeRevealingAt = try c.decodeIfPresent(Float.self, forKey: .closeRevealingAt) ?? d.closeRevealingAt
        curfew = try c.decodeIfPresent(Curfew.self, forKey: .curfew) ?? d.curfew
        nightRevealingFrames = try c.decodeIfPresent(Int.self, forKey: .nightRevealingFrames) ?? d.nightRevealingFrames
        exposedStrongAt = try c.decodeIfPresent(Float.self, forKey: .exposedStrongAt) ?? d.exposedStrongAt
        exposedFramesNeeded = try c.decodeIfPresent(Int.self, forKey: .exposedFramesNeeded) ?? d.exposedFramesNeeded
        partBars = d.partBars.merging(try c.decodeIfPresent([String: Float].self, forKey: .partBars) ?? [:]) { $1 }
        closeSceneAt = try c.decodeIfPresent(Float.self, forKey: .closeSceneAt) ?? d.closeSceneAt
        sceneBacking = try c.decodeIfPresent(Float.self, forKey: .sceneBacking) ?? d.sceneBacking
    }

    /// Defaults, overridden by `file` when it exists. A broken file is
    /// ignored rather than stopping the guard.
    public static func load(from file: URL) -> Settings {
        guard let data = try? Data(contentsOf: file) else { return Settings() }
        return (try? JSONDecoder().decode(Settings.self, from: data)) ?? Settings()
    }
}
