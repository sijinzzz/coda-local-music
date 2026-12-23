import SwiftUI

/// Main view: shows the sentence large, plus how to add the widget
/// to the lock screen. No network, no login, no settings.
struct ContentView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                Text("何时忘却营营")
                    .font(.system(size: 36, weight: .bold))
                    .padding(.top, 48)

                Text("这句话会显示在锁屏小组件上。")
                    .font(.body)
                    .foregroundStyle(.secondary)

                VStack(alignment: .leading, spacing: 14) {
                    Text("添加到锁屏")
                        .font(.headline)

                    Text("1. 长按锁屏，进入编辑\n2. 点“自定”\n3. 选择“锁定屏幕”\n4. 点“添加小组件”\n5. 找到并选择“锁屏一句”")
                        .font(.body)
                        .lineSpacing(6)
                }

                Spacer()
            }
            .padding(.horizontal, 24)
        }
    }
}
