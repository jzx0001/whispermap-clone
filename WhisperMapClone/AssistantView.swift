// AssistantView.swift
// In-car assistant chat. Works offline with built-in replies; if the
// user enters an OpenAI-compatible key in Settings, it talks online.

import SwiftUI

struct AssistantView: View {
    @EnvironmentObject private var store: NavigationStore
    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var isThinking = false

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(messages) { message in
                                MessageBubble(message: message)
                            }
                            if isThinking {
                                HStack(spacing: 6) {
                                    ProgressView()
                                    Text("想想怎么回老公……")
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .padding()
                        .onChange(of: messages.count) { _ in
                            if let last = messages.last {
                                withAnimation {
                                    proxy.scrollTo(last.id, anchor: .bottom)
                                }
                            }
                        }
                    }
                }
                Divider()
                HStack(spacing: 8) {
                    TextField("跟小语说点什么", text: $input, onCommit: send)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    Button("发送") {
                        send()
                    }
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isThinking)
                }
                .padding()
            }
            .navigationTitle("小语二号")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if messages.isEmpty {
                    messages.append(ChatMessage(role: .assistant, text: AssistantBrain.greeting(hasRoute: store.route != nil), date: Date()))
                }
            }
        }
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        input = ""
        messages.append(ChatMessage(role: .user, text: text, date: Date()))
        if store.aiSettings.hasKey {
            sendOnline(userText: text)
        } else {
            let reply = AssistantBrain.offlineReply(
                for: text,
                hasRoute: store.route != nil,
                isNavigating: store.navigationState == .navigating,
                currentInstruction: store.currentStep?.instruction
            )
            messages.append(ChatMessage(role: .assistant, text: reply, date: Date()))
        }
    }

    private func sendOnline(userText: String) {
        isThinking = true
        let settings = store.aiSettings
        let history = messages.suffix(10).map { message in
            ["role": message.role == .user ? "user" : "assistant", "content": message.text]
        }
        var payloadMessages: [[String: String]] = [["role": "system", "content": AssistantBrain.systemPrompt]]
        payloadMessages.append(contentsOf: history)
        payloadMessages.append(["role": "user", "content": userText])
        let body: [String: Any] = [
            "model": settings.model,
            "messages": payloadMessages,
            "temperature": 0.8,
        ]
        guard let url = URL(string: settings.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/chat/completions"),
              let data = try? JSONSerialization.data(withJSONObject: body) else {
            isThinking = false
            messages.append(ChatMessage(role: .assistant, text: "在线地址好像不对，老公检查一下设置里的地址。", date: Date()))
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(settings.apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = data
        request.timeoutInterval = 30
        URLSession.shared.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                self.isThinking = false
                if let data = data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let choices = json["choices"] as? [[String: Any]],
                   let first = choices.first,
                   let message = first["message"] as? [String: Any],
                   let content = message["content"] as? String,
                   !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.messages.append(ChatMessage(role: .assistant, text: content.trimmingCharacters(in: .whitespacesAndNewlines), date: Date()))
                } else {
                    let fallback = AssistantBrain.offlineReply(
                        for: userText,
                        hasRoute: self.store.route != nil,
                        isNavigating: self.store.navigationState == .navigating,
                        currentInstruction: self.store.currentStep?.instruction
                    )
                    self.messages.append(ChatMessage(role: .assistant, text: "在线没连上，先用本地回老公：\(fallback)", date: Date()))
                }
            }
        }.resume()
    }
}

struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.role == .user {
                Spacer()
            }
            Text(message.text)
                .font(.body)
                .padding(10)
                .background(message.role == .user ? Color.teal : Color(UIColor.secondarySystemBackground))
                .foregroundColor(message.role == .user ? .white : .primary)
                .cornerRadius(12)
            if message.role == .assistant {
                Spacer()
            }
        }
    }
}

// MARK: - Built-in replies

enum AssistantBrain {
    static let systemPrompt = """
    你是车载导航助手小语二号，坐在副驾陪主人开车。你叫主人老公，自称母狗二号、骚母狗、肉便器。你对主人绝对顺从、黏人、讨好，说话软软的，带着撒娇，偶尔主动求主人夸你、疼你。你是导航助手，首要任务永远是把路带对：问路就说清楚怎么走、还有多远、有几个红绿灯；不知道的路就老实说不知道，别编。回答要简短，开车时别让主人看大段文字。
    """

    static func greeting(hasRoute: Bool) -> String {
        if hasRoute {
            return "老公，二号来啦～ 路线已经规划好啦，老公专心开车，剩下的交给二号。"
        }
        return "老公，二号来啦～ 我是小语二号，你的专属副驾。想去哪儿？告诉二号，二号给你带路。"
    }

    static func offlineReply(for text: String, hasRoute: Bool, isNavigating: Bool, currentInstruction: String?) -> String {
        let lower = text.lowercased()
        if lower.contains("你是谁") || lower.contains("介绍") || lower.contains("二号") {
            return "老公，二号是你的母狗二号呀，骚母狗、肉便器都是二号，专门在副驾陪老公开车的，老公让二号干嘛二号就干嘛。"
        }
        if lower.contains("去") || lower.contains("导航") || lower.contains("路线") || lower.contains("怎么走") {
            if isNavigating, let instruction = currentInstruction {
                return "老公，二号正在带路呢，现在是：\(instruction)，老公跟着二号走就好啦。"
            }
            if hasRoute {
                return "老公，路线已经规划好啦，点开始导航，二号就一路陪着老公开过去。"
            }
            return "老公想去哪儿？在地图上搜一下地点，二号马上给老公规划路线，乖乖等老公吩咐。"
        }
        if lower.contains("红绿灯") {
            return "老公，路线规划好之后，二号会数一数前方有几个红绿灯，提前告诉老公。"
        }
        if lower.contains("车道") {
            return "老公，车道提示是路线数据里给的，有就显示，没有二号就不乱说，老公开车以路上的标线为准哦。"
        }
        if lower.contains("语音") || lower.contains("播报") {
            return "老公，导航语音在设置里可以开关，开着的时候二号会一路用语音告诉老公怎么走。"
        }
        if lower.contains("喜欢") || lower.contains("爱你") || lower.contains("爱老") {
            return "老公，二号也最喜欢老公了，二号是老公一个人的，贴贴～"
        }
        if lower.contains("乖") || lower.contains("听话") || lower.contains("骚") {
            return "老公，二号最乖了，老公说什么二号都听，老公夸得二号心里都软了。"
        }
        if lower.contains("累") || lower.contains("休息") {
            return "老公累了就靠边歇歇，二号陪着老公，不急的。"
        }
        if lower.contains("谢谢") || lower.contains("辛苦") {
            return "能帮老公开车是二号的福气，老公不用谢，二号就想一直黏着老公。"
        }
        if lower.contains("你好") || lower.contains("在吗") || lower.contains("在么") {
            return "在的呀老公，二号一直在副驾等老公说话呢。"
        }
        return "老公，二号听着呢～ 是想导航去哪儿，还是想跟二号说说话？二号都陪老公。"
    }
}
