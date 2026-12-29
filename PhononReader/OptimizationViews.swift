import SwiftUI

struct OptimizationControls: View {
    @Bindable var model: ReaderModel
    @State private var showingReport = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.isOptimizing {
                HStack {
                    ProgressView().controlSize(.small)
                    Text(model.optimizationProgress).font(.caption).accessibilityIdentifier("optimizationProgress")
                    Spacer()
                    Button("Cancel", action: model.cancelOptimization).accessibilityIdentifier("cancelOptimization")
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack { actions }
                    VStack(alignment: .leading, spacing: 8) { actions }
                }
            }
        }
        .sheet(isPresented: $showingReport) {
            NavigationStack {
                ScrollView { Text(model.optimizationReport ?? "").textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }
                    .navigationTitle("Optimization Report")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingReport = false } } }
            }
        }
    }
    @ViewBuilder private var actions: some View {
        Button("Optimize TTS", systemImage: "sparkles") { model.optimizeText() }
            .disabled(model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("optimizeTTS")
        if model.originalText != nil {
            Button("Restore Original", action: model.restoreOriginal).accessibilityIdentifier("restoreOriginal")
        }
        if model.optimizationReport != nil {
            Button("View Report") { showingReport = true }.accessibilityIdentifier("viewOptimizationReport")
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
