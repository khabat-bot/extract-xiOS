import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct ContentView: View {
    @StateObject private var model = ConversionModel()

    private let mint = Color(red: 0.20, green: 0.86, blue: 0.67)

    private var isoType: UTType {
        UTType(filenameExtension: "iso") ?? .data
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.07, blue: 0.12),
                    Color(red: 0.05, green: 0.18, blue: 0.17)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    header
                    pickerCard

                    if model.isWorking {
                        workingCard
                    }

                    if let error = model.errorMessage {
                        errorCard(error)
                    }

                    if let message = model.completionMessage {
                        completionCard(message)
                    }

                    howItWorksCard
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .fileImporter(
            isPresented: $model.isImporterPresented,
            allowedContentTypes: [.folder, isoType],
            allowsMultipleSelection: false,
            onCompletion: { result in
                model.handleImport(result)
            }
        )
        .sheet(
            item: $model.sharePayload,
            onDismiss: {
                model.shareSheetDismissed()
            }
        ) { payload in
            ShareSheet(items: [payload.shareURL]) {
                model.shareFinished()
            }
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(mint.opacity(0.16))
                    .frame(width: 82, height: 82)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(mint.opacity(0.45), lineWidth: 1)
                    .frame(width: 82, height: 82)
                Image(systemName: "opticaldisc.fill")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(mint)
            }
            .padding(.top, 16)

            Text("xiOS")
                .font(.system(size: 42, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)

            Text("Convert Xbox game files on your iPhone or iPad.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.68))
                .multilineTextAlignment(.center)
        }
    }

    private var pickerCard: some View {
        VStack(spacing: 16) {
            Button(action: model.chooseInput) {
                HStack(spacing: 10) {
                    Image(systemName: "folder.badge.plus")
                        .font(.headline)
                    Text(model.isWorking ? "Working..." : "Choose ISO or Game Folder")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .tint(mint)
            .foregroundStyle(Color(red: 0.02, green: 0.12, blue: 0.10))
            .disabled(model.isBusy)

            Text("Everything runs on this device. Nothing is uploaded.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.white.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(.white.opacity(0.10), lineWidth: 1)
        )
    }

    private var workingCard: some View {
        HStack(spacing: 14) {
            ProgressView()
                .tint(mint)
                .scaleEffect(1.15)
            VStack(alignment: .leading, spacing: 4) {
                Text("Converting")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(model.workingTitle)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.68))
                    .lineLimit(2)
                Text("Large game files can take a while. Keep the app open.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.50))
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(.white.opacity(0.07))
        )
    }

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.88))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.orange.opacity(0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.orange.opacity(0.35), lineWidth: 1)
        )
    }

    private func completionCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(mint)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.88))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(mint.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(mint.opacity(0.30), lineWidth: 1)
        )
    }

    private var howItWorksCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("How it works")
                .font(.headline)
                .foregroundStyle(.white)

            instructionRow(
                icon: "opticaldisc",
                title: "ISO file",
                detail: "The game files are extracted and shared as a ZIP archive."
            )

            Divider()
                .overlay(.white.opacity(0.10))

            instructionRow(
                icon: "folder.fill",
                title: "Game folder",
                detail: "The folder is packed into an Xbox ISO file."
            )

            Divider()
                .overlay(.white.opacity(0.10))

            instructionRow(
                icon: "square.and.arrow.up",
                title: "Share sheet",
                detail: "When conversion finishes, save the result to Files or another app."
            )
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func instructionRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(mint)
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(mint.opacity(0.12))
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.60))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#Preview {
    ContentView()
}
