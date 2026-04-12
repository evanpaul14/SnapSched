import SwiftUI

struct ProcessingView: View {

    let source: InputSource

    @State private var stepText = ""

    private var steps: [String] {
        switch source {
        case .image: ["Reading image…", "Extracting text…", "Parsing event details…"]
        case .voice: ["Processing speech…", "Parsing event details…"]
        }
    }

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            ProgressView()
                .controlSize(.extraLarge)
                .tint(.accentColor)

            VStack(spacing: 8) {
                Text(stepText)
                    .font(.headline)
                    .contentTransition(.numericText())
                    .animation(.easeInOut, value: stepText)

                Text("All processing happens on-device.\nYour image never leaves your device.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()
        }
        .padding()
        .navigationTitle("Processing")
        .navigationBarBackButtonHidden(true)
        .task {
            stepText = steps[0]
            for step in steps.dropFirst() {
                try? await Task.sleep(for: .seconds(1.2))
                stepText = step
            }
        }
    }
}
