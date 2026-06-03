import SwiftUI

struct SettingsView: View {
    @ObservedObject var vm: UsageViewModel
    @State private var inputKey = ""
    @Binding var isPresented: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("API Key 设置")
                .font(.headline)

            SecureField("输入 API Key", text: $inputKey)
                .textFieldStyle(.roundedBorder)

            HStack(spacing: 12) {
                Button("保存") {
                    let key = inputKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !key.isEmpty else { return }
                    vm.saveAPIKey(key)
                    isPresented = false
                    Task { await vm.loadData() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(inputKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if vm.isConfigured {
                    Button("删除已保存的 Key") {
                        vm.removeAPIKey()
                        inputKey = ""
                    }
                    .foregroundColor(.red)
                }

                Spacer()

                Button("关闭") { isPresented = false }
                    .buttonStyle(.bordered)
            }
        }
        .padding(20)
        .frame(width: 360)
    }
}
