import SwiftUI

struct IOSAboutView: View {
    @Environment(\.lingoTheme) private var theme
    private var version: String { "\(Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "未知") (\(Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "未知"))" }
    private var license: String { Bundle.main.url(forResource:"ECDICT-LICENSE",withExtension:"txt").flatMap { try? String(contentsOf:$0,encoding:.utf8) } ?? "版权文件缺失，请重新构建。" }
    private var revision: String {
        guard let url=Bundle.main.url(forResource:"dictionary-manifest",withExtension:"json"),let data=try? Data(contentsOf:url),let manifest=try? JSONSerialization.jsonObject(with:data) as? [String:Any] else { return "未知" }
        return manifest["revision"] as? String ?? "未知"
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:LingoSpacing.sectionVertical) {
                LabeledContent("Lingoholism for iOS",value:version)
                LingoHairline()
                VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                    Text("ECDICT · skywind3000 · MIT License").font(.headline)
                    Text("词典版本 · "+revision).font(.caption).foregroundStyle(theme.textSecondary).textSelection(.enabled)
                    Text("随App打包的只读词典；用户数据独立存于本机SQLite。R2资料库与媒体只读。密钥仅存此设备Keychain。").font(.subheadline).foregroundStyle(theme.textSecondary)
                }
                LingoHairline()
                Text(license).font(.footnote.monospaced()).textSelection(.enabled)
            }.padding(LingoSpacing.pageHorizontal)
        }.background(theme.surface).foregroundStyle(theme.textPrimary).navigationTitle("关于 Lingoholism").navigationBarTitleDisplayMode(.inline)
    }
}
