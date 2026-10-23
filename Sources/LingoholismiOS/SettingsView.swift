import SwiftUI
import LingoCore

struct IOSSettingsView: View {
    @EnvironmentObject private var model: IOSAppModel
    @Environment(\.lingoTheme) private var theme
    @State private var access=""
    @State private var secret=""
    @State private var aiKey=""
    @State private var message=""
    @State private var testingAI=false
    @State private var clearR2=false
    @State private var clearAI=false
    @State private var license=false
    @State private var clearCache=false
    var body: some View {
        Form {
            Section {
                TextField("HTTPS Endpoint",text:$model.endpoint).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel("R2 Endpoint")
                TextField("Bucket",text:$model.bucket).textInputAutocapitalization(.never).autocorrectionDisabled().accessibilityLabel("R2 Bucket")
                SecureField(model.savedAccess ? "Access Key ID · 留空保留" : "Access Key ID",text:$access).textInputAutocapitalization(.never).autocorrectionDisabled().privacySensitive()
                SecureField(model.savedSecret ? "Secret Access Key · 留空保留" : "Secret Access Key",text:$secret).textInputAutocapitalization(.never).autocorrectionDisabled().privacySensitive()
                Button("保存 R2 配置") { saveR2() }.frame(minHeight:LingoControl.minimumHitArea)
                Button(model.loading ? "正在读取 library.json…" : "测试连接并刷新索引") {
                    if saveR2() { Task { await model.refresh();message=model.contentMessage ?? "同步成功 · \(model.items.filter { $0.source == .r2 }.count) 个 R2 条目" } }
                }.frame(minHeight:LingoControl.minimumHitArea).disabled(model.loading)
                if model.savedAccess || model.savedSecret { Button("删除 R2 密钥",role:.destructive) { clearR2=true }.frame(minHeight:LingoControl.minimumHitArea) }
            } header: { Text("R2 · 只读资料库") } footer: { Text(model.savedR2 ? "密钥已存入 iOS Keychain；与 Mac 独立。Endpoint 不含路径或桶名。" : "在 iPhone 重新录入凭据；资料库与媒体始终只读。") }
            .listRowBackground(theme.surface)
            Section {
                SecureField(model.savedAI ? "API Key · 留空保留" : "DeepSeek API Key",text:$aiKey).textInputAutocapitalization(.never).autocorrectionDisabled().privacySensitive()
                LabeledContent("模型",value:DeepSeekConnection.model)
                Button("保存 API Key") { saveAI() }.frame(minHeight:LingoControl.minimumHitArea)
                Button(testingAI ? "正在校验…" : "测试 DeepSeek 连接") {
                    if saveAI() {
                        testingAI=true
                        Task { defer { testingAI=false };do { message=try await model.testAI() } catch { message=error.localizedDescription } }
                    }
                }.frame(minHeight:LingoControl.minimumHitArea).disabled(testingAI)
                if model.savedAI { Button("删除 DeepSeek Key",role:.destructive) { clearAI=true }.frame(minHeight:LingoControl.minimumHitArea) }
            } header: { Text("DeepSeek") } footer: { Text("Key 仅存 iOS Keychain。字幕点词可按需请求语境解释；固定模型、关闭思考并拒绝重定向。") }
            .listRowBackground(theme.surface)
            Section {
                Toggle("英文字幕",isOn:$model.english).tint(theme.brandSolid).id("subtitle.en")
                Toggle("中文字幕",isOn:$model.chinese).tint(theme.brandSolid).id("subtitle.zh")
                Toggle("逐句字幕自动跟随",isOn:$model.autoFollow).tint(theme.brandSolid).id("transcript.follow")
                Toggle("查词时暂停",isOn:$model.pauseLookup).tint(theme.brandSolid)
                    .id("lookup.pause")
                Picker("默认速度",selection:$model.speed) {
                    ForEach([0.5,0.75,1,1.25,1.5],id:\.self) { Text(String(format:"%.2fx",$0)).tag($0) }
                }.id("playback.speed")
            } header: { Text("播放偏好") } footer: { Text("英文/中文字幕与底部列表开关一致；播放器CC两语言独立保存。默认速度即时应用于当前播放器，并用于新打开的媒体。查词关闭后恢复打开前状态，手动播放操作优先。") }
            .listRowBackground(theme.surface)
            Section {
                LabeledContent("媒体缓存占用",value:ByteCountFormatter.string(fromByteCount:model.cacheBytes,countStyle:.file))
                LabeledContent("实际媒体字节",value:String(model.cacheBytes)+" bytes")
                Picker("容量上限",selection:Binding(get:{model.cacheLimit},set:{model.setCacheLimit($0)})) {
                    ForEach([Int64(512*1024*1024),Int64(1024*1024*1024),MediaCache.defaultLimit,Int64(4*1024*1024*1024)],id:\.self) { value in
                        Text(ByteCountFormatter.string(fromByteCount:value,countStyle:.file)).tag(value)
                    }
                }
                Button("清除媒体缓存",role:.destructive) { clearCache=true }.frame(minHeight:44)
            } header: { Text("R2 媒体自动缓存") } footer: { Text("播放时自动缓存，完整缓存可离线播放。超限按最久未播放淘汰；正在播放的媒体保留。索引、字幕和封面单独缓存，不计入此容量。") }
            .listRowBackground(theme.surface)
            Section {
                NavigationLink("关于 Lingoholism") { IOSAboutView() }
                Text(model.dictionaryVersion)
                Button("ECDICT · MIT License") { license=true }.frame(minHeight:LingoControl.minimumHitArea)
            }.listRowBackground(theme.surface)
            if !message.isEmpty { Section { Text(message).textSelection(.enabled).foregroundStyle(theme.textSecondary) }.listRowBackground(theme.surface) }
            if let error=model.errorMessage { Section { Text(error).foregroundStyle(theme.danger) }.listRowBackground(theme.surface) }
        }.onAppear { model.leavePlayer();model.cacheBytes=model.mediaCache?.usage ?? 0 }
            .task { for await _ in Timer.publish(every:2,on:.main,in:.common).autoconnect().values { model.cacheBytes=model.mediaCache?.usage ?? 0 } }
            .confirmationDialog("清除本机媒体缓存？",isPresented:$clearCache,titleVisibility:.visible) { Button("清除媒体缓存",role:.destructive) { model.clearMediaCache() } }
            .scrollContentBackground(.hidden).background(theme.canvas).foregroundStyle(theme.textPrimary)
            .navigationTitle("设置").navigationBarTitleDisplayMode(.inline).toolbar(.visible,for:.navigationBar)
            .confirmationDialog("删除此设备的 R2 密钥？",isPresented:$clearR2,titleVisibility:.visible) {
                Button("删除 R2 密钥",role:.destructive) { do { try model.saveR2(access:"",secret:"",clear:true);message="R2 密钥已删除。" } catch { message=error.localizedDescription } }
            }
            .confirmationDialog("删除此设备的 DeepSeek Key？",isPresented:$clearAI,titleVisibility:.visible) {
                Button("删除 API Key",role:.destructive) { do { try model.saveAI(key:"",clear:true);message="DeepSeek Key 已删除。" } catch { message=error.localizedDescription } }
            }
            .sheet(isPresented:$license) {
                NavigationStack {
                    ScrollView { Text(licenseText).font(.footnote.monospaced()).textSelection(.enabled).padding(LingoSpacing.pageHorizontal) }
                        .background(theme.canvas).foregroundStyle(theme.textPrimary).navigationTitle("ECDICT · MIT")
                        .toolbar { ToolbarItem(placement:.confirmationAction) { Button("完成") { license=false }.frame(minHeight:LingoControl.minimumHitArea) } }
                }.presentationCornerRadius(LingoRadius.sheet)
            }
    }
    @discardableResult private func saveR2() -> Bool {
        do { try model.saveR2(access:access,secret:secret);access="";secret="";message="R2 配置已保存，密钥仅在 iOS Keychain。";return true }
        catch { message=error.localizedDescription;return false }
    }
    @discardableResult private func saveAI() -> Bool {
        do { try model.saveAI(key:aiKey);aiKey="";message="DeepSeek Key 已存入 iOS Keychain。";return true }
        catch { message=error.localizedDescription;return false }
    }
    private var licenseText: String { Bundle.main.url(forResource:"ECDICT-LICENSE",withExtension:"txt").flatMap { try? String(contentsOf:$0,encoding:.utf8) } ?? "版权文件缺失，请重新构建。" }
}
