// Modified BCD Material (GPL-3.0 section 5): this block was appended to BCDAddGameLive.swift by the build workflow.
// It holds DRIV3R's own game layer: the fixed touch controls, the settings written onto the game's library entry,
// the start screen, the round menu button and the pause and settings screen that replace BCD's own.
// Includes work from BCD by thebcd69 (https://github.com/thebcd69/bcd-games), GPL-3.0 with BCD's section 7 terms.

// MARK: - Graphics quality

/// Four presets. High is tuned on an iPhone 14 Pro Max; Extreme is for chips after the A16; Medium and Low are for older phones.
/// The sizes and frame rates are first guesses (UNMEASURED): only High is meant to be right on the owner's phone.
enum DRIV3RQuality: String, CaseIterable, Identifiable, Hashable {
    case low, medium, high, extreme
    var id: String { rawValue }

    var title: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        case .extreme: return "Extreme"
        }
    }

    /// Pixels the game draws.
    private var pixels: Double {
        switch self {
        case .low: return 230_400        // 640 x 360
        case .medium: return 518_400     // 960 x 540
        case .high: return 921_600       // 1280 x 720
        case .extreme: return 2_073_600  // 1920 x 1080
        }
    }

    /// LibraryEntry.fpsMode: 1 = 60, 3 = 30, 4 = 40.
    var fpsMode: Int {
        switch self {
        case .low: return 3
        case .medium: return 4
        case .high, .extreme: return 1
        }
    }

    /// "WxH" in this screen's own shape.
    var resolution: String {
        // BCD's own sizing (width a multiple of 8). High is exactly BCD's default, the size build 1022 ran on the owner's phone.
        let d = ResolutionChoices.shape(ResolutionChoices.screen, pixels: Int(pixels))
        return "\(d.w)x\(d.h)"
    }

    /// What the picker offers: up to the tier that suits this phone, never above it (a 14 Pro Max is not offered Extreme).
    static var offered: [DRIV3RQuality] {
        let limit = allCases.firstIndex(of: forThisPhone) ?? 2
        return Array(allCases.prefix(limit + 1))
    }

    private static let key = "driv3r.quality"

    /// The player's choice, else the one that suits this phone.
    static var current: DRIV3RQuality {
        get {
            if let raw = UserDefaults.standard.string(forKey: key), let q = DRIV3RQuality(rawValue: raw) { return q }
            return forThisPhone
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    /// From the model identifier: iPhone14,x (A15) medium; iPhone13,x and older low; iPhone15,x (A16, the 14 Pro Max and the
    /// iPhone 15) high; iPhone16 and later extreme; any iPad and anything unknown high.
    static var forThisPhone: DRIV3RQuality {
        var info = utsname()
        uname(&info)
        let id = withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(_SYS_NAMELEN)) { String(cString: $0) }
        }
        guard id.hasPrefix("iPhone"), let major = Int(id.dropFirst("iPhone".count).prefix { $0.isNumber }) else { return .high }
        if major >= 16 { return .extreme }
        if major == 15 { return .high }
        if major == 14 { return .medium }
        return .low
    }
}

// MARK: - The controls

/// The fixed touch controls (50% opaque, icons and no letters). The pad names are the XInput ones BCD's touch pad sends.
/// FIRST GUESS of what each button does in DRIV3R: to be corrected once the game's own Controller Setup page is seen.
enum DRIV3RControls {
    private static func pad(_ name: String, _ x: Double, _ y: Double, _ scale: Double = 1.0, icon: String? = nil,
                            zone: TouchControl.DynamicZone? = nil) -> TouchControl {
        var c = TouchControl()
        c.nx = x
        c.ny = y
        c.scale = scale
        c.action = .pad(name)
        if let icon { c.face = TouchControl.Face(text: "sf:" + icon) }   // drawn as a symbol by the patch in BCDTouchFace
        c.zone = zone
        return c
    }

    /// A keyboard key as an icon button. The game's own "press enter" screen has no controller answer, so Enter is a key.
    private static func key(_ vk: Int32, _ x: Double, _ y: Double, _ scale: Double = 1.0, icon: String) -> TouchControl {
        var c = TouchControl()
        c.nx = x
        c.ny = y
        c.scale = scale
        c.action = .key(vk)
        c.face = TouchControl.Face(text: "sf:" + icon)
        return c
    }

    static func list() -> [TouchControl] {
        [
            // Left thumb: move or steer. Its zone is the lower left, so a thumb can land anywhere there.
            pad("LS", 0.14, 0.70, 2.0, zone: TouchControl.DynamicZone(w: 0.42, h: 0.72, ox: 0, oy: 0, follow: true, hideIdle: nil)),
            // Right thumb: the camera. The whole right half is its zone and nothing is drawn until it is touched.
            pad("RS", 0.72, 0.60, 2.0, zone: TouchControl.DynamicZone(w: 0.52, h: 1.0, ox: 0, oy: 0, follow: true, hideIdle: true)),
            pad("RT", 0.90, 0.20, 1.2, icon: "flame.fill"),
            pad("RB", 0.78, 0.20, 1.0, icon: "chevron.right"),
            pad("LT", 0.08, 0.20, 1.2, icon: "hand.raised.fill"),
            pad("LB", 0.20, 0.20, 1.0, icon: "chevron.left"),
            pad("Y", 0.84, 0.44, 1.0, icon: "car.fill"),
            pad("A", 0.84, 0.80, 1.0, icon: "figure.run"),
            pad("X", 0.76, 0.62, 1.0, icon: "arrow.clockwise"),
            pad("B", 0.92, 0.62, 1.0, icon: "p.circle.fill"),
            pad("View", 0.64, 0.90, 0.8, icon: "camera.fill"),
            pad("Menu", 0.50, 0.09, 0.8, icon: "pause.fill"),
            key(0x0D, 0.58, 0.09, 0.8, icon: "return"),
        ]
    }
}

// MARK: - What is written onto the game's entry

enum DRIV3RDefaults {
    /// Sets everything the player never has to visit BCD's settings for. Runs before every start, so the entry that
    /// build 1022 saved gets it too.
    static func apply(_ entry: inout LibraryEntry) {
        let quality = DRIV3RQuality.current
        entry.touchControls = true
        entry.controls = DRIV3RControls.list()
        entry.controlLayout = nil
        entry.controlOpacity = 0.5
        entry.controlSize = 1.0
        entry.orientationLock = "landscape"
        entry.controllerMode = "dinput"
        entry.resolution = quality.resolution
        entry.fpsMode = quality.fpsMode
        entry.config = "# DRIV3R defaults, written before every start\n"
            + "env.MADEIRA_TOUCH_MOUSE = 1\n"
            + "env.MADEIRA_PAD_EARLY_SLOT = 1\n"
        // Touch the screen where you mean: no pointer to push around, no hold-for-mouse.
        InputSettings.shared.directTouch = true
        InputSettings.shared.relative = false
        InputSettings.shared.touchMode = false
        writeFeel(for: entry)
    }

    /// BCD keeps a game's touch feel in Application Support/bcd-session-feel.json, keyed by its Windows path.
    private static func writeFeel(for entry: LibraryEntry) {
        guard let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent(BCDSessionFeelFile.name) else { return }
        var all = BCDSessionFeelFile.decode(try? Data(contentsOf: url))
        let key = BCDSessionFeelFile.key(forWindowsPath: entry.windowsPath)
        var feel = all[key] ?? BCDSessionFeel()
        feel.floatingSticks = true      // the thumb lands anywhere in a stick's zone
        feel.touchMouse = "1"           // a touch that misses the buttons is a touch on the game (menus)
        feel.controlColor = "white"     // plain white controls
        feel.hideAfter = nil
        all[key] = feel
        guard let data = BCDSessionFeelFile.encode(all) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

// MARK: - Camera speed and menu taps

/// How far the right stick is pushed for a given thumb movement. Half to start.
enum DRIV3RLook {
    private static let key = "driv3r.look"
    static var scale: Double {
        get {
            let v = UserDefaults.standard.double(forKey: key)
            return v > 0 ? min(max(v, 0.25), 1) : 0.5
        }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}

/// A stick's zone covers much of the screen, the game's menus included, so a short tap that never moved is passed to the game
/// as a touch at that spot. The spot is worked out exactly as BCD's own direct touch does it: the touch's place in the game
/// view, mapped by the game view's own `mapPoint` (picture size, black bars and all). No pointer is shown or kept.
@MainActor enum DRIV3RTap {
    static func send(_ touch: UITouch) {
        guard let game = MetalBackedView.keyboardTarget else { return }
        let (x, y) = game.mapPoint(touch.location(in: game))
        winios_post_touch_move(x, y)                  // the game sees the spot first, so a menu entry lights up under the finger
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { winios_post_touch_down(x, y) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { winios_post_touch_up(x, y) }
    }
}

// MARK: - Start screen

/// Replaces BCDStartingScreen: the logo on black and one plain line. A failure stays visible, in plain words.
struct DRIV3RStartingScreen: View {
    @ObservedObject var feed: BCDStartingFeed
    let insets: EdgeInsets
    let act: (BCDStartingAction) -> Void

    var body: some View {
        let info = feed.info
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 18) {
                if let logo = DRIV3RLogo.image {
                    Image(uiImage: logo).resizable().scaledToFit().frame(maxWidth: 360, maxHeight: 150)
                } else {
                    Text("DRIV3R").font(.system(size: 44, weight: .black)).foregroundStyle(.yellow)
                }
                if let failure = info.failure {
                    Text(failure)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)
                    if info.canClose {
                        Button("Close") { act(.close) }
                            .buttonStyle(.borderedProminent).tint(.red)
                    }
                } else {
                    ProgressView().tint(.white)
                    Text("Starting").font(.system(size: 15, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                }
            }
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - Menu button, pause and settings

/// Replaces BCDMenuButton. It keeps BCD's place for the button (the top right corner, which the player can drag).
struct DRIV3RMenuButton: View {
    let dragging: Bool
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.black.opacity(0.5), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
        .opacity(dragging ? 1 : 0.55)
        .accessibilityLabel("Settings")
    }
}

/// Replaces BCDInGameMenu: pauses the game, and offers Resume, Graphics quality, Licences and Quit.
struct DRIV3RPauseMenu: View {
    let insets: EdgeInsets
    let close: () -> Void
    @State private var quality = DRIV3RQuality.current
    @State private var look = DRIV3RLook.scale
    @State private var showLicences = false
    @State private var confirmQuit = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    if let logo = DRIV3RLogo.image {
                        Image(uiImage: logo).resizable().scaledToFit().frame(maxHeight: 96)
                    }
                    if showLicences { licences } else { main }
                }
                .frame(maxWidth: 440)
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(.white)
        .onAppear { BCDPauseLive.pause() }
        .onDisappear { BCDPauseLive.resume() }
        .confirmationDialog("Quit the game?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit game", role: .destructive) { LibraryModel.shared.requestQuit() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var main: some View {
        VStack(spacing: 14) {
            Button { close() } label: {
                Text("Resume").font(.system(size: 17, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent).tint(.red)

            VStack(alignment: .leading, spacing: 8) {
                Text("Graphics quality").font(.system(size: 15, weight: .semibold))
                Picker("Graphics quality", selection: $quality) {
                    ForEach(DRIV3RQuality.offered) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: quality) { _, new in DRIV3RQuality.current = new }
                Text("Applies the next time the game starts.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text("Camera speed: \(Int((look * 100).rounded()))%").font(.system(size: 15, weight: .semibold))
                Slider(value: $look, in: 0.25...1, step: 0.05)
                    .tint(.red)
                    .onChange(of: look) { _, new in DRIV3RLook.scale = new }
            }

            Button { showLicences = true } label: {
                Text("Licences").frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.bordered).tint(.white)

            Button(role: .destructive) { confirmQuit = true } label: {
                Text("Quit game").frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.bordered)
        }
    }

    private var licences: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Licences").font(.system(size: 17, weight: .semibold))
            Text("Includes work from BCD by thebcd69 (https://github.com/thebcd69/bcd-games).")
                .font(.system(size: 13))
            Text("This app is free software under the GNU General Public License version 3, with the additional terms of BCD's section 7. Its source and build recipe are at https://github.com/b4ttycre4se/wipport.")
                .font(.system(size: 13)).foregroundStyle(.white.opacity(0.8))
            Button { showLicences = false } label: {
                Text("Back").frame(maxWidth: .infinity, minHeight: 40)
            }
            .buttonStyle(.bordered).tint(.white)
        }
    }
}
