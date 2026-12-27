//
//  enigma talk: first screen and server setup.
//  Replaces Shared/Views/Onboarding/SimpleXInfo.swift of simplex-chat (AGPLv3).
//  Copyright © 2022 SimpleX Chat, © 2026 enigma talk. Licensed under AGPLv3.
//

import SwiftUI
import SimpleXChat

enum EnigmaColor {
    static let ink = Color(red: 11 / 255, green: 43 / 255, blue: 30 / 255)
    static let deep = Color(red: 11 / 255, green: 59 / 255, blue: 40 / 255)
    static let mid = Color(red: 31 / 255, green: 122 / 255, blue: 82 / 255)
    static let light = Color(red: 143 / 255, green: 217 / 255, blue: 174 / 255)
    static let pale = Color(red: 237 / 255, green: 249 / 255, blue: 241 / 255)
}

/// Server addresses come from Local.xcconfig through Info.plist. They hold passwords, so they are never in the source code.
enum EnigmaServers {
    static let sourceURL = URL(string: value("EnigmaSourceURL")) ?? URL(string: "https://github.com/simplex-chat/simplex-chat")!

    static var smp: [String] { list("EnigmaSMP") }
    static var xftp: [String] { list("EnigmaXFTP") }
    static var ice: [String] { list("EnigmaICE") }
    static var isConfigured: Bool { !smp.isEmpty && !xftp.isEmpty && !ice.isEmpty }

    private static func value(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }

    private static func list(_ key: String) -> [String] {
        value(key).split(separator: " ").map(String.init)
    }
}

enum EnigmaSetupError: LocalizedError {
    case notConfigured
    case notSaved

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "このアプリにはサーバーの設定が入っていません。"
        case .notSaved: return "サーバーの設定を保存できませんでした。"
        }
    }
}

/// Turns off the preset operators and uses only the enigma talk servers for the current profile.
func applyEnigmaServers() async throws {
    guard EnigmaServers.isConfigured, parseRTCIceServers(EnigmaServers.ice) != nil else { throw EnigmaSetupError.notConfigured }
    UserDefaults.standard.set(EnigmaServers.ice, forKey: DEFAULT_WEBRTC_ICE_SERVERS)
    UserDefaults.standard.set(true, forKey: DEFAULT_WEBRTC_POLICY_RELAY)

    var servers = try await getUserServers()
    for i in servers.indices where servers[i].operator != nil {
        servers[i].operator?.enabled = false
    }
    if !servers.contains(where: { $0.operator == nil }) {
        servers.append(UserOperatorServers(operator: nil, smpServers: [], xftpServers: [], chatRelays: []))
    }
    if let i = servers.firstIndex(where: { $0.operator == nil }) {
        addEnigmaServers(EnigmaServers.smp, &servers[i].smpServers)
        addEnigmaServers(EnigmaServers.xftp, &servers[i].xftpServers)
    }
    try await setUserServers(userServers: servers)

    // check what was saved: no message may go to the preset servers by mistake
    let saved = try await getUserServers()
    let own = saved.first(where: { $0.operator == nil })
    guard !saved.contains(where: { $0.operator?.enabled == true }),
          own?.smpServers.contains(where: { $0.enabled }) == true,
          own?.xftpServers.contains(where: { $0.enabled }) == true
    else { throw EnigmaSetupError.notSaved }
    let conditions = try await getServerOperators()
    await MainActor.run { ChatModel.shared.conditions = conditions }
}

private func addEnigmaServers(_ addresses: [String], _ servers: inout [UserServer]) {
    for address in addresses {
        if let i = servers.firstIndex(where: { $0.server == address }) {
            servers[i].enabled = true
        } else {
            servers.append(UserServer(serverId: nil, server: address, preset: false, tested: nil, enabled: true, deleted: false))
        }
    }
}

private func completeEnigmaOnboarding() {
    onboardingStageDefault.set(.onboardingComplete)
    dismissAllSheets(animated: false) {
        DispatchQueue.main.async {
            ChatModel.shared.onboardingStage = .onboardingComplete
        }
    }
}

struct SimpleXInfo: View {
    var onboarding: Bool

    var body: some View {
        if onboarding {
            EnigmaStartView()
        } else {
            EnigmaAboutView()
        }
    }
}

/// The first screen: a name, then straight to the chats.
struct EnigmaStartView: View {
    @State private var name = ""
    @State private var busy = false
    @FocusState private var nameFocused: Bool

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var canStart: Bool { !busy && !trimmedName.isEmpty && validDisplayName(trimmedName) }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 22) {
                Image("enigma-mark")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 140, maxHeight: 140)
                    .accessibilityHidden(true)
                Image("enigma-wordmark")
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 320)
                    .accessibilityLabel("enigma talk")
                Text(verbatim: "相手にしか、読めない会話。")
                    .font(.title3.weight(.medium))
                    .foregroundColor(.white)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 24)

            ZStack(alignment: .top) {
                EnigmaCard(color: EnigmaColor.mid)
                EnigmaCard(color: EnigmaColor.light).padding(.top, 38)
                form.padding(.top, 76)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(EnigmaColor.deep.ignoresSafeArea())
        .navigationBarHidden(true)
        .onAppear { setLastVersionDefault() }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: "あなたの名前")
                .font(.title2.weight(.semibold))
                .foregroundColor(EnigmaColor.ink)
            TextField("", text: $name, prompt: Text(verbatim: "友達に見える名前").foregroundColor(Color(red: 0.29, green: 0.42, blue: 0.36)))
                .accessibilityLabel(Text(verbatim: "友達に見える名前"))
                .focused($nameFocused)
                .submitLabel(.go)
                .onSubmit { if canStart { start() } }
                .foregroundColor(EnigmaColor.ink)
                .padding(.horizontal, 26)
                .frame(height: 64)
                .background(EnigmaColor.pale)
                .clipShape(Capsule())
            Button(action: start) {
                ZStack {
                    if busy {
                        ProgressView().tint(.white)
                    } else {
                        Text(verbatim: "はじめる").font(.title3.weight(.semibold))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 64)
                .foregroundColor(.white)
                .background(EnigmaColor.ink.opacity(canStart || busy ? 1 : 0.45))
                .clipShape(Capsule())
            }
            .disabled(!canStart)
            Text(verbatim: "電話番号もメールもいりません")
                .font(.subheadline)
                .foregroundColor(Color(red: 0.24, green: 0.36, blue: 0.30))
                .frame(maxWidth: .infinity)
        }
        .padding(EdgeInsets(top: 30, leading: 24, bottom: 16, trailing: 24))
        .background(EnigmaCard(color: .white))
    }

    private func start() {
        nameFocused = false
        busy = true
        let m = ChatModel.shared
        do {
            guard EnigmaServers.isConfigured else { throw EnigmaSetupError.notConfigured }
            AppChatState.shared.set(.active)
            m.currentUser = try apiCreateActiveUser(Profile(displayName: trimmedName, fullName: ""))
            UserDefaults.standard.set(false, forKey: DEFAULT_PRIVACY_SHOW_FILE_ENCRYPTION)
            try startChat(onboarding: true)
            // if the app stops here, the next start shows EnigmaServersView, which sets the servers
            onboardingStageDefault.set(.step3_ChooseServerOperators)
        } catch let error {
            busy = false
            showAlert("はじめられませんでした", message: enigmaErrorText(error))
            return
        }
        Task {
            do {
                try await applyEnigmaServers()
                await MainActor.run { completeEnigmaOnboarding() }
            } catch let error {
                await MainActor.run {
                    m.onboardingStage = .step3_ChooseServerOperators
                    showAlert("サーバーを設定できませんでした", message: enigmaErrorText(error))
                }
            }
        }
    }
}

/// Shown when the servers could not be set on the first screen.
struct EnigmaServersView: View {
    @State private var busy = false

    var body: some View {
        VStack(spacing: 24) {
            Image("enigma-mark").resizable().scaledToFit().frame(width: 110).accessibilityHidden(true)
            Text(verbatim: "サーバーの設定が必要です")
                .font(.title2.weight(.semibold))
                .foregroundColor(.white)
            Button {
                run()
            } label: {
                ZStack {
                    if busy {
                        ProgressView().tint(EnigmaColor.ink)
                    } else {
                        Text(verbatim: "もう一度設定する").font(.title3.weight(.semibold))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 64)
                .foregroundColor(EnigmaColor.ink)
                .background(EnigmaColor.light)
                .clipShape(Capsule())
            }
            .disabled(busy)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EnigmaColor.deep.ignoresSafeArea())
        .navigationBarHidden(true)
        .onAppear { if !busy { run() } }
    }

    private func run() {
        busy = true
        Task {
            do {
                try await applyEnigmaServers()
                await MainActor.run { completeEnigmaOnboarding() }
            } catch let error {
                await MainActor.run {
                    busy = false
                    showAlert("サーバーを設定できませんでした", message: enigmaErrorText(error))
                }
            }
        }
    }
}

struct EnigmaAboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image("logo").resizable().scaledToFit().frame(maxWidth: 240).accessibilityLabel("enigma talk")
                Text(verbatim: "メッセージ、写真、動画、通話を、送る人と受け取る人の端末だけで読めるように暗号化します。電話番号やメールアドレスは使いません。")
                Text(verbatim: "このアプリは、オープンソースの SimpleX Chat をもとに作られた非公式の派生版です。SimpleX Chat Ltd とは関係がなく、承認も受けていません。SimpleX network と互換性があります。")
                Text(verbatim: "ライセンスは GNU AGPL v3 です。変更後のプログラムは下のリンクで公開しています。")
                Link(destination: EnigmaServers.sourceURL) { Text(verbatim: "プログラムを見る").font(.headline) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
    }
}

private struct EnigmaCard: View {
    var color: Color

    var body: some View {
        EnigmaTopRounded(radius: 40).fill(color).ignoresSafeArea(edges: .bottom)
    }
}

private struct EnigmaTopRounded: Shape {
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: [.topLeft, .topRight],
            cornerRadii: CGSize(width: radius, height: radius)
        ).cgPath)
    }
}

private func enigmaErrorText(_ error: Error) -> String {
    (error as? EnigmaSetupError)?.errorDescription ?? responseError(error)
}

let textSpace = Text(verbatim: " ")

let textNewLine = Text(verbatim: "\n")

struct SimpleXInfo_Previews: PreviewProvider {
    static var previews: some View {
        SimpleXInfo(onboarding: true)
    }
}
