#!/usr/bin/env python3
"""Turns a clean checkout of simplex-chat (see upstream.txt) into the enigma talk iOS app.

Usage: overlay/apply.py <simplex-chat checkout>
Every edit names the exact upstream text and how often it occurs, so an upstream change stops the script
instead of leaving a half-changed app.
"""
import pathlib, plistlib, re, shutil, sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = pathlib.Path(sys.argv[1]).resolve()
IOS = ROOT / "apps/ios"
BUNDLE = "com.enigmatalk.app"
LINK_SCHEME = "enigmatalk"


def edit(path, *pairs):
    f = IOS / path
    s = f.read_text(encoding="utf-8")
    for old, new, count in pairs:
        n = s.count(old)
        if n != count:
            sys.exit(f"{path}: expected {count} of {old[:70]!r}, found {n}")
        s = s.replace(old, new)
    f.write_text(s, encoding="utf-8")


def cut(path, start, end, new=""):
    """Replaces from start up to, not including, end."""
    f = IOS / path
    s = f.read_text(encoding="utf-8")
    if s.count(start) != 1:
        sys.exit(f"{path}: expected one {start[:70]!r}, found {s.count(start)}")
    i = s.index(start)
    j = s.find(end, i + len(start))
    if j < 0:
        sys.exit(f"{path}: no {end[:70]!r} after {start[:50]!r}")
    f.write_text(s[:i] + new + s[j:], encoding="utf-8")


def plist(path, change):
    f = IOS / path
    d = plistlib.loads(f.read_bytes())
    change(d)
    f.write_bytes(plistlib.dumps(d, sort_keys=False))


# --- identity: bundle ids, app group, team
pbx = "SimpleX.xcodeproj/project.pbxproj"
f = IOS / pbx
s = f.read_text(encoding="utf-8")
if "chat.simplex.app" not in s:
    sys.exit("the overlay is already applied: start from a clean checkout")
s = s.replace("chat.simplex.app", BUNDLE).replace("chat.simplex.SimpleXChat", BUNDLE + ".core").replace("chat.simplex.Tests-iOS", BUNDLE + ".tests")
s, n = re.subn(r"DEVELOPMENT_TEAM = 5NN7GUYB6T;", 'DEVELOPMENT_TEAM = "$(ENIGMA_TEAM_ID)";', s)
if n == 0:
    sys.exit("no upstream team id in the project")
s = re.sub(r"(INFOPLIST_KEY_NS\w+UsageDescription = \")SimpleX ", r"\1enigma talk ", s)
s = s.replace('INFOPLIST_KEY_CFBundleDisplayName = "SimpleX NSE"', 'INFOPLIST_KEY_CFBundleDisplayName = "enigma talk"')
s = s.replace('INFOPLIST_KEY_CFBundleDisplayName = "SimpleX SE"', 'INFOPLIST_KEY_CFBundleDisplayName = "enigma talk"')
f.write_text(s, encoding="utf-8")

for path in IOS.rglob("*.swift"):
    s = path.read_text(encoding="utf-8")
    t = s.replace("group.chat.simplex.app", "group." + BUNDLE).replace('"5NN7GUYB6T.chat.simplex.app"', f'"{BUNDLE}"').replace('"chat.simplex.app', f'"{BUNDLE}')
    if t != s:
        path.write_text(t, encoding="utf-8")


def entitlements(d):
    d["com.apple.security.application-groups"] = ["group." + BUNDLE]
    d["keychain-access-groups"] = ["$(AppIdentifierPrefix)" + BUNDLE]
    # need Apple's approval, or belong to SimpleX's own domains and push server
    for k in ("aps-environment", "com.apple.developer.associated-domains", "com.apple.developer.networking.multicast",
              "com.apple.developer.device-information.user-assigned-device-name", "com.apple.developer.usernotifications.filtering"):
        d.pop(k, None)


for p in ("SimpleX (iOS).entitlements", "SimpleX NSE/SimpleX NSE.entitlements", "SimpleX SE/SimpleX SE.entitlements"):
    plist(p, entitlements)


def info(d):
    d["CFBundleDisplayName"] = "enigma talk"
    d["BGTaskSchedulerPermittedIdentifiers"] = [BUNDLE + ".receive"]
    for t in d["CFBundleURLTypes"]:
        t["CFBundleURLName"] = t["CFBundleURLName"].replace("chat.simplex.app", BUNDLE)
        t["CFBundleURLSchemes"] = [LINK_SCHEME if x == "simplexchat" else x for x in t["CFBundleURLSchemes"]]
    # the export compliance question is for the account holder to answer in App Store Connect
    d.pop("ITSAppUsesNonExemptEncryption", None)
    d["EnigmaSMP"] = "$(ENIGMA_SMP)"
    d["EnigmaXFTP"] = "$(ENIGMA_XFTP)"
    d["EnigmaICE"] = "$(ENIGMA_ICE)"
    d["EnigmaSourceURL"] = "$(ENIGMA_SOURCE_URL)"


plist("SimpleX--iOS--Info.plist", info)
edit("Shared/ContentView.swift", ('appLinkScheme = "simplexchat"', f'appLinkScheme = "{LINK_SCHEME}"', 1),
     # What's new is about SimpleX releases and its fundraising
     ("let showWhatsNew = shouldShowWhatsNew()", "let showWhatsNew = false", 1))

# --- first screen and servers
shutil.copy(HERE / "SimpleXInfo.swift", IOS / "Shared/Views/Onboarding/SimpleXInfo.swift")
cut("Shared/Views/Onboarding/OnboardingView.swift", "            case .step2_CreateProfile:\n", "            case .onboardingComplete: EmptyView()", """\
            case .step2_CreateProfile:
                SimpleXInfo(onboarding: true)
            case .step3_CreateSimpleXAddress, .step3_ChooseServerOperators, .step4_SetNotificationsMode, .step4_NetworkCommitments:
                EnigmaServersView()
""")
edit("Shared/Views/Onboarding/CreateProfile.swift", ("""\
                m.users = try listUsers()
                try getUserChatData()
""", """\
                m.users = try listUsers()
                try getUserChatData()
                // each profile has its own list of servers
                Task {
                    do {
                        try await applyEnigmaServers()
                    } catch let error {
                        await MainActor.run { showAlert("サーバーを設定できませんでした", message: responseError(error)) }
                    }
                }
""", 1))
# without its own servers a call must fail rather than go through SimpleX's
cut("Shared/Views/Call/WebRTCClient.swift", "    let defaultIceServers: [WebRTC.RTCIceServer] = [\n", "    // Spec: spec/services/calls.md#initializeCall",
    "    let defaultIceServers: [WebRTC.RTCIceServer] = []\n\n")

# --- settings: no purchases, fundraising or contacts of SimpleX Chat Ltd
sv = "Shared/Views/UserSettings/SettingsView.swift"
cut(sv, "            let badgeRow = badgeRowTexts()\n", '            Section(header: Text("Advanced settings")')
cut(sv, "            if isInUS {\n", '        .navigationTitle("Your settings")', "        }\n")
cut(sv, "                NavigationLink {\n                    WhatsNewView(viaSettings: true", "                NavigationLink {\n                    SimpleXInfo(onboarding: false)")
edit(sv, ('Text("About SimpleX Chat")', 'Text(verbatim: "enigma talk について")', 1))
cut(sv, '            Section(header: Text("Contact")', '        .navigationTitle("Help & support")', "        }\n")
edit("Shared/Views/Onboarding/WhatsNewView.swift", ("let isInUS = {", "let isInUS = false\n\nprivate let isInUSUpstream = {", 1))

# --- colours
edit("SimpleXChat/Theme/Color.swift", ("let SimplexBlue = Color(0, 136, 255, a: 255)", "let SimplexBlue = Color(31, 122, 82, a: 255)\nlet EnigmaLight = Color(143, 217, 174, a: 255)", 1))
edit("SimpleXChat/Theme/ThemeTypes.swift",
     ("public let DarkColorPalette = Colors(\n    primary: SimplexBlue,\n    primaryVariant: SimplexBlue,", "public let DarkColorPalette = Colors(\n    primary: EnigmaLight,\n    primaryVariant: EnigmaLight,", 1),
     ("    primaryVariant2: Color(0xFF18262E),\n    sentMessage: Color(0xFF18262E),\n    sentQuote: Color(0xFF1D3847),", "    primaryVariant2: Color(0xFF0B3B28),\n    sentMessage: Color(0xFF0B3B28),\n    sentQuote: Color(0xFF14563B),", 1),
     ("    primaryVariant2: Color(0xFFE9F7FF),\n    sentMessage: Color(0xFFE9F7FF),\n    sentQuote: Color(0xFFD6F0FF),", "    primaryVariant2: Color(0xFFDDF5E6),\n    sentMessage: Color(0xFFDDF5E6),\n    sentQuote: Color(0xFFC3EBD2),", 1))
edit("Shared/Assets.xcassets/AccentColor.colorset/Contents.json",
     ('"blue" : "1.000"', '"blue" : "0.322"', 1), ('"green" : "0.533"', '"green" : "0.478"', 1), ('"red" : "0.000"', '"red" : "0.122"', 1))

cards = "Shared/Views/NewChat/OnboardingCards.swift"
cut(cards, "    static let lightStops: [Gradient.Stop] = [\n", "    static let gradientAngle", """\
    static let lightStops: [Gradient.Stop] = [
        .init(color: Color(red: 0.76, green: 0.92, blue: 0.82), location: 0.0),
        .init(color: Color(red: 0.87, green: 0.96, blue: 0.90), location: 0.6),
        .init(color: Color(red: 0.95, green: 0.99, blue: 0.96), location: 1.0)
    ]

    static let darkStops: [Gradient.Stop] = [
        .init(color: Color(red: 0.03, green: 0.15, blue: 0.10), location: 0.2),
        .init(color: Color(red: 0.05, green: 0.24, blue: 0.16), location: 0.6),
        .init(color: Color(red: 0.12, green: 0.48, blue: 0.32), location: 1.0)
    ]

""")

# --- icons and logos
shutil.copytree(HERE / "Assets.xcassets", IOS / "Shared/Assets.xcassets", dirs_exist_ok=True)

# --- Japanese text: the app is called enigma talk; text about SimpleX Chat's own servers, team and audit stays as it is
KEEP = re.compile(r"push server|developers|audited|for terminal|SimpleX Chat servers|SimpleX servers|How SimpleX works")
ja = IOS / "ja.lproj/Localizable.strings"
out = []
for line in ja.read_text(encoding="utf-8").split("\n"):
    m = re.match(r'^("(?:[^"\\]|\\.)*") = ("(?:[^"\\]|\\.)*");$', line)
    if m and "SimpleX" in m[2] and not KEEP.search(m[1]):
        line = f"{m[1]} = {re.sub(r'SimpleX(?: Chat|チャット| チャット)?', 'enigma talk', m[2])};"
    out.append(line)
have = {m[1] for m in (re.match(r'^"((?:[^"\\]|\\.)*)" = ', x) for x in out) if m}
SPEC = re.compile(r"%(?:\d+\$)?(?:lld|ld|@|d)")
for n, row in enumerate((HERE / "ja.txt").read_text(encoding="utf-8").splitlines(), 1):
    key, _, value = row.partition("|")
    if not value or '"' in row or SPEC.findall(key) != SPEC.findall(value):
        sys.exit(f"ja.txt line {n}: {row!r}")
    if key not in have:
        out += [f'"{key}" = "{value}";', ""]
        have.add(key)
ja.write_text("\n".join(out), encoding="utf-8")
for p in IOS.glob("*.lproj/*InfoPlist.strings"):
    p.write_text(p.read_text(encoding="utf-8").replace('"SimpleX"', '"enigma talk"').replace("SimpleX", "enigma talk"), encoding="utf-8")

# --- upstream code must not name what was replaced
left = [str(p.relative_to(IOS)) for p in IOS.rglob("*") if p.suffix in (".swift", ".plist", ".entitlements", ".pbxproj")
        and re.search(r"5NN7GUYB6T|group\.chat\.simplex|turn\.simplex\.im:443\?transport=tcp\"\]", p.read_text(encoding="utf-8", errors="ignore"))]
if left:
    sys.exit("still names the upstream app or its call servers: " + ", ".join(left))
print("enigma talk: overlay applied")
