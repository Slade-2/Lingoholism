import SwiftUI
import LingoCore

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var access=""
    @State private var secret=""
    @State private var aiKey=""
    @State private var message=""
    @State private var showLicense=false
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.s6) {
                PageHeading(title:"偏好设置",subtitle:"让每一段观看和学习体验，都更符合你的习惯。")
                VStack(alignment:.leading,spacing:LingoSpacing.s6) {
                    group("R2 连接 · 只读") {
                        fieldRow("Endpoint",detail:"仅 HTTPS，不含桶名或路径") { TextField("https://…r2.cloudflarestorage.com",text:$model.endpoint).textFieldStyle(.roundedBorder).frame(width:330) }
                        fieldRow("Bucket",detail:"默认私有桶 media") { TextField("media",text:$model.bucket).textFieldStyle(.roundedBorder).frame(width:220) }
                        fieldRow("Access Key ID",detail:model.savedAccess ? "已保存到 Keychain" : "尚未保存") { SecureField(model.savedAccess ? "留空保留已存密钥" : "输入 Access Key ID",text:$access).textFieldStyle(.roundedBorder).frame(width:260) }
                        fieldRow("Secret Access Key",detail:model.savedSecret ? "已保存到 Keychain" : "尚未保存") { SecureField(model.savedSecret ? "留空保留已存密钥" : "输入 Secret Access Key",text:$secret).textFieldStyle(.roundedBorder).frame(width:260) }
                        HStack {
                            Button("保存 R2 配置",action:saveR2).buttonStyle(LingoButtonStyle(primary:true))
                            Button(model.r2Testing ? "正在测试…" : "测试连接") { if saveR2Result() { Task { await model.testR2() } } }.buttonStyle(LingoButtonStyle()).disabled(model.r2Testing)
                            if model.savedAccess || model.savedSecret { Button("清除 R2 密钥") { do { try model.saveConfiguration(access:"",secret:"",deepSeek:"",clearR2:true); message="R2 密钥已清除。" } catch { message=error.localizedDescription } }.buttonStyle(LingoButtonStyle()) }
                        }.padding(LingoSpacing.s4)
                        statusRow(model.r2Status)
                        statusRow("资料库最近读取：\(model.lastSync)")
                    }
                    group("学习数据同步") {
                        HStack {
                            Button("立即同步") { Task { await model.syncNow() } }.buttonStyle(LingoButtonStyle(primary:true)).disabled(model.syncing)
                            if model.syncing { ProgressView().controlSize(.small) }
                        }.padding(LingoSpacing.s4)
                        statusRow(model.syncStatus)
                    }
                    group("DeepSeek · 语境解释") {
                        fieldRow("API Key",detail:model.savedDeepSeek ? "已保存到 Keychain" : "尚未保存") { SecureField(model.savedDeepSeek ? "留空保留已存密钥" : "输入 DeepSeek API Key",text:$aiKey).textFieldStyle(.roundedBorder).frame(width:260) }
                        fieldRow("模型",detail:"仅用于字幕语境解释") { Text(DeepSeekConnection.model).foregroundStyle(LingoColors.brandText).textSelection(.enabled) }
                        HStack {
                            Button("保存 API Key") { _=saveAI() }.buttonStyle(LingoButtonStyle(primary:true))
                            Button(model.deepSeekTesting ? "正在测试…" : "测试连接") { if saveAI() { Task { await model.testDeepSeek() } } }.buttonStyle(LingoButtonStyle()).disabled(model.deepSeekTesting)
                            if model.savedDeepSeek { Button("清除 API Key") { do { try model.saveAI(key:"",clear:true); message="DeepSeek API Key 已清除。" } catch { message=error.localizedDescription } }.buttonStyle(LingoButtonStyle()) }
                        }.padding(LingoSpacing.s4)
                        statusRow(model.deepSeekStatus)
                    }
                    group("播放与字幕") {
                        fieldRow("字幕显示",detail:"仅控制播放器当前句；默认双语，右侧逐句列表始终双语") {
                            SubtitleModeButton()
                        }
                        fieldRow("默认播放速度",detail:"即时调整播放速度，不改变音调") {
                            Picker("默认播放速度",selection:$model.speed) { ForEach([0.5,0.75,1,1.25,1.5],id:\.self) { Text(String(format:"%.2fx",$0)).tag($0) } }.labelsHidden().frame(width:110).onChange(of:model.speed) { _,v in model.savePreference("playback.speed",String(v)) }
                        }
                        toggleRow("查词时暂停",detail:"默认开启，关闭词卡后恢复打开前状态；手动操作优先",value:$model.pauseLookup,key:"lookup.pause")
                        toggleRow("字幕列表自动跟随",detail:"跟随当前句；手动滚动后可回到当前句",value:$model.autoFollow,key:"transcript.follow")
                    }
                    group("学习与发音") {
                        fieldRow("单词发音",detail:"使用系统 TTS 的 en-US 美式音色，不保存音频") { Text("系统语音").foregroundStyle(LingoColors.textSecondary) }
                        toggleRow("App 内复习提醒",detail:"有到期词条时在侧栏提示，不发送系统通知",value:$model.reminder,key:"review.reminder")
                    }
                    group("关于") {
                        fieldRow("Lingoholism for Mac",detail:"本地优先 · 无后台、无埋点") { HStack { Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:40,height:40);Text(version).foregroundStyle(LingoColors.brandText) } }
                        fieldRow("词典版本",detail:"ECDICT · skywind3000 · MIT License") { Text(model.dictionaryVersion).font(LingoTypography.supporting) }
                        Button("查看 ECDICT 版权声明") { showLicense=true }.buttonStyle(LingoButtonStyle()).padding(LingoSpacing.s4)
                    }
                    if !message.isEmpty { Text(message).foregroundStyle(LingoColors.brandText).textSelection(.enabled) }
                }.frame(maxWidth:760).frame(maxWidth:.infinity)
            }.padding(LingoSpacing.s8)
        }.sheet(isPresented:$showLicense) {
            VStack(alignment:.leading,spacing:LingoSpacing.s4) {
                Text("ECDICT · MIT License").font(LingoTypography.sectionTitle)
                ScrollView { Text(license).font(.system(size:12,design:.monospaced)).textSelection(.enabled) }
                Button("关闭") { showLicense=false }.keyboardShortcut(.cancelAction)
            }.padding(LingoSpacing.s6).frame(width:620,height:480)
        }
    }
    private var version: String { "\(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "0.1.0") (\(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "1"))" }
    private var license: String { Bundle.main.url(forResource:"ECDICT-LICENSE",withExtension:"txt").flatMap { try? String(contentsOf:$0,encoding:.utf8) } ?? "版权文件缺失，请重新构建 App。" }
    private func group<Content: View>(_ title: String,@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment:.leading,spacing:LingoSpacing.s3) {
            Text(title).font(LingoTypography.sectionTitle).accessibilityAddTraits(.isHeader)
            VStack(spacing:0,content:content).background(LingoColors.surface).clipShape(RoundedRectangle(cornerRadius:LingoRadius.card)).overlay(RoundedRectangle(cornerRadius:LingoRadius.card).stroke(LingoColors.border,lineWidth:1))
        }
    }
    private func fieldRow<Content: View>(_ title: String,detail: String,@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing:0) {
            HStack(spacing:LingoSpacing.s4) {
                VStack(alignment:.leading,spacing:LingoSpacing.s1) { Text(title).font(LingoTypography.cardTitle); Text(detail).font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary).fixedSize(horizontal:false,vertical:true) }
                Spacer(minLength:LingoSpacing.s4); content().accessibilityLabel(title)
            }.padding(LingoSpacing.s4)
            Rectangle().fill(LingoColors.border).frame(height:1)
        }
    }
    private func toggleRow(_ title: String,detail: String,value: Binding<Bool>,key: String) -> some View {
        fieldRow(title,detail:detail) { Toggle(title,isOn:value).labelsHidden().toggleStyle(.switch).tint(LingoColors.brandSolid).onChange(of:value.wrappedValue) { _,v in model.savePreference(key,String(v)) } }
    }
    private func statusRow(_ text: String) -> some View { Text(text).font(LingoTypography.supporting).foregroundStyle(LingoColors.textSecondary).frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,LingoSpacing.s4).padding(.bottom,LingoSpacing.s3).accessibilityLabel(text) }
    private func saveR2() { _=saveR2Result() }
    private func saveR2Result() -> Bool {
        do { try model.saveConfiguration(access:access,secret:secret,deepSeek:""); access=""; secret=""; message="R2 配置已保存；密钥仅存 Keychain。"; return true }
        catch { message=error.localizedDescription; return false }
    }
    private func saveAI() -> Bool {
        do { try model.saveAI(key:aiKey); aiKey=""; message="DeepSeek 配置已保存到 Keychain。"; return true }
        catch { message=error.localizedDescription; return false }
    }
}
