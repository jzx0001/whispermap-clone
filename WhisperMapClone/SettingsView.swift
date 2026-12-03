// SettingsView.swift
// Settings: AI key for online chat, voice toggle, data management and
// about. The app is free; there is no subscription anywhere in here.

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: NavigationStore
    @State private var apiKey = ""
    @State private var baseURL = ""
    @State private var model = ""
    @State private var savedMessage: String?

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("小语二号 · 在线对话（可选）")) {
                    SecureField("API Key（不填就是离线模式）", text: $apiKey)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    TextField("接口地址", text: $baseURL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    TextField("模型", text: $model)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    Text("填 OpenAI 兼容接口的 Key 才会联网对话；不填就用本机离线回复。Key 只存在本机。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Button("保存") {
                        var settings = store.aiSettings
                        settings.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                        settings.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                        settings.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.aiSettings = settings
                        savedMessage = settings.hasKey ? "已保存，在线对话已开启" : "已保存，离线模式"
                    }
                    if let savedMessage = savedMessage {
                        Text(savedMessage)
                            .font(.footnote)
                            .foregroundColor(.teal)
                    }
                }

                Section(header: Text("导航")) {
                    Toggle("导航语音播报", isOn: $store.voiceEnabled)
                    HStack {
                        Text("语音")
                        Spacer()
                        Text(store.voiceEnabled ? "开" : "关")
                            .foregroundColor(.secondary)
                    }
                    Text("语音用本机系统朗读，不联网、不收费。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section(header: Text("数据")) {
                    Button("清空行程记录") {
                        store.clearTrips()
                    }
                    .foregroundColor(.red)
                    Text("收藏地点和行程记录只存在本机，删 App 就没了。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section(header: Text("关于")) {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text("1.0.0（Build 1）")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("地图数据")
                        Spacer()
                        Text("OpenStreetMap")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("路线数据")
                        Spacer()
                        Text("OSRM")
                            .foregroundColor(.secondary)
                    }
                    Text("WhisperMap 复刻版：全部免费，没有订阅、没有付费墙、不连原版服务器。车道提示来自路线数据，仅供参考；红绿灯数量来自公开数据，查不到时会隐藏。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Section(header: Text("CarPlay")) {
                    Text("连上车机后，在 CarPlay 上打开本 App 即可看到车机地图、路线预览、转向提示和预计到达。真车上显示需要苹果批准的 CarPlay 权限进到签名描述文件里，没有它车机不显示；模拟器里不受这个限制。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("设置")
            .onAppear {
                apiKey = store.aiSettings.apiKey
                baseURL = store.aiSettings.baseURL
                model = store.aiSettings.model
            }
        }
    }
}
