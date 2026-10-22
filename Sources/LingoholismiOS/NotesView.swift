import SwiftUI
import LingoCore

struct IOSNotes: View {
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    @State private var editing=false
    @State private var note: UserStore.Note?
    @State private var deleting: UserStore.Note?
    var body: some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                Button { note=nil;editing=true } label: { Label("在当前位置添加笔记",systemImage:"square.and.pencil") }.buttonStyle(LingoButtonStyle(primary:true))
                if coordinator.notes.isEmpty { EmptyState(title:"还没有笔记",detail:"记录当前媒体的想法；笔记保留对应时间码。",symbol:"note.text") }
                ForEach(coordinator.notes) { entry in
                    VStack(alignment:.leading,spacing:LingoSpacing.elementGap) {
                        Button(playerTime(Double(entry.timeMs)/1000)) { coordinator.seek(Double(entry.timeMs)/1000) }.buttonStyle(LingoButtonStyle()).accessibilityLabel("跳到笔记时间")
                        Text(entry.text).textSelection(.enabled)
                        HStack {
                            Button("编辑") { note=entry;editing=true }.buttonStyle(LingoButtonStyle())
                            Spacer()
                            Button("删除",role:.destructive) { deleting=entry }.frame(minWidth:44,minHeight:44)
                        }
                    }.lingoCard()
                }
            }.padding(LingoSpacing.pageHorizontal)
        }.sheet(isPresented:$editing) { IOSNoteEditor(coordinator:coordinator,note:note) }
            .confirmationDialog("删除这条笔记？",isPresented:Binding(get:{deleting != nil},set:{if !$0 {deleting=nil}}),titleVisibility:.visible) {
                Button("删除笔记",role:.destructive) { if let deleting { coordinator.deleteNote(deleting) };deleting=nil }
            }
    }
}
private struct IOSNoteEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.lingoTheme) private var theme
    @ObservedObject var coordinator: PlaybackCoordinator
    let note: UserStore.Note?
    @State private var text: String
    private let timeMs: Int
    init(coordinator: PlaybackCoordinator,note: UserStore.Note?) {
        self.coordinator=coordinator;self.note=note;_text=State(initialValue:note?.text ?? "");timeMs=note?.timeMs ?? Int(coordinator.clock.position*1000)
    }
    var body: some View {
        NavigationStack {
            VStack(alignment:.leading,spacing:LingoSpacing.cardGap) {
                Text("时间 \(playerTime(Double(timeMs)/1000))").font(.subheadline.monospacedDigit()).foregroundStyle(theme.textSecondary)
                TextEditor(text:$text).scrollContentBackground(.hidden).padding(LingoSpacing.elementGap).background(theme.surface,in:RoundedRectangle(cornerRadius:LingoRadius.field)).accessibilityLabel("笔记内容")
                if let error=coordinator.error { Text(error).foregroundStyle(theme.danger) }
            }.padding(LingoSpacing.pageHorizontal).background(theme.canvas).foregroundStyle(theme.textPrimary)
                .navigationTitle(note == nil ? "添加笔记" : "编辑笔记").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() }.frame(minHeight:44) }
                    ToolbarItem(placement:.confirmationAction) {
                        Button("保存") {
                            coordinator.saveNote(text,id:note?.id,timeMs:timeMs)
                            if coordinator.notes.contains(where:{$0.text == text && $0.timeMs == timeMs}) { dismiss() }
                        }.frame(minHeight:44).disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                }
        }.presentationCornerRadius(LingoRadius.sheet)
    }
}
