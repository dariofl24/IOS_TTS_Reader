import SwiftUI

struct OptimizationProgress: View {
    let model: ReaderModel

    var body: some View {
        HStack {
            ProgressView().controlSize(.small)
            Text(model.optimizationProgress).font(.caption).accessibilityIdentifier("optimizationProgress")
            Spacer()
            Button("Cancel", action: model.cancelOptimization).accessibilityIdentifier("cancelOptimization")
        }
    }
}

struct OptimizationMenu: View {
    let model: ReaderModel
    @Binding var showingReport: Bool

    var body: some View {
        Button("Optimize TTS", systemImage: "sparkles", action: model.optimizeText)
            .disabled(!model.canSave || model.isOptimizing)
            .accessibilityIdentifier("optimizeTTS")
        if model.originalText != nil {
            Button("Restore Original", systemImage: "arrow.uturn.backward", action: model.restoreOriginal)
                .disabled(model.isOptimizing)
                .accessibilityIdentifier("restoreOriginal")
        }
        if model.optimizationReport != nil {
            Button("View Report", systemImage: "doc.text") { showingReport = true }
                .disabled(model.isOptimizing)
                .accessibilityIdentifier("viewOptimizationReport")
        }
    }
}

struct OptimizationFeedback: ViewModifier {
    @Bindable var model: ReaderModel
    func body(content: Content) -> some View {
        content.alert("Optimization Failed", isPresented: Binding(get: { model.optimizationError != nil }, set: { if !$0 { model.optimizationError = nil } })) {
            Button("OK", role: .cancel) { model.optimizationError = nil }
        } message: { Text(model.optimizationError ?? "") }
    }
}
