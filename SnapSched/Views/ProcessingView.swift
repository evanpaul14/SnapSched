import SwiftUI

struct ProcessingView: View {

    @State private var stepText = "Reading image…"
    private let steps = ["Reading image…", "Extracting text…", "Parsing event details…"]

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
            // Cycle through step labels to show progress to the user.
            for step in steps.dropFirst() {
                try? await Task.sleep(for: .seconds(1.2))
                stepText = step
            }
        }
    }
}
