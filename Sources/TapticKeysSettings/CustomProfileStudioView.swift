import SwiftUI
import TapticKeysCore

/// Interactive tactile studio pairing a vertical intensity pill slider with a
/// 2D dot-matrix XY pad and live waveform preview mapped directly onto real
/// Force Touch Taptic Engine pulses.
///
/// UI design inspired by Keeby (https://getkeeby.com/) ;)
struct CustomProfileStudioView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var viewModel: SettingsViewModel

    @State private var isDraggingIntensity = false
    @State private var isDraggingPad = false
    @State private var isTestingWaveform = false

    private let controlHeight: CGFloat = 196
    private let sliderWidth: CGFloat = 58
    private let padInset: CGFloat = 16
    private let dotSpacing: CGFloat = 20

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                hapticWaveformPreview
                    .frame(width: 196, height: 34)
                    .help(viewModel.customWaveformSummary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Haptic waveform preview")
                    .accessibilityValue(viewModel.customWaveformSummary)

                Spacer()

                SettingsPillButton("Test", systemImage: "waveform") {
                    viewModel.testPulse(.keyDown)
                    triggerWaveformFlash()
                }

                SettingsPillButton("Reset") {
                    viewModel.resetCustomStudio()
                }
            }

            Divider()
                .opacity(colorScheme == .dark ? 0.14 : 0.1)

            HStack(alignment: .top, spacing: 18) {
                intensityColumn
                xyPadColumn
            }
        }
        .padding(18)
        .background(studioBackground, in: RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(studioBorder, lineWidth: 1)
        )
    }

    // MARK: - Vertical Intensity Pill

    private var intensityColumn: some View {
        VStack(spacing: 8) {
            // Spacer matching the top corner labels above the XY pad so both controls align vertically.
            Text(" ")
                .font(.system(size: 11.5, weight: .medium))
                .accessibilityHidden(true)

            GeometryReader { geo in
                let height = geo.size.height
                let minFillRatio = 0.22
                let visualRatio = minFillRatio + (1.0 - minFillRatio) * viewModel.customTuning.intensity
                let fillHeight = height * visualRatio

                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(trackFill)

                    Rectangle()
                        .fill(sliderFill)
                        .frame(height: fillHeight)

                    Image(systemName: "waveform")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(sliderIconColor)
                        .padding(.bottom, 16)
                        .allowsHitTesting(false)
                }
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(innerBorder, lineWidth: 0.75)
                )
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDraggingIntensity = true
                            let normalized = 1.0 - Double(value.location.y / max(height, 1))
                            viewModel.updateCustomStudio(intensity: normalized)
                        }
                        .onEnded { _ in
                            isDraggingIntensity = false
                        }
                )
            }
            .frame(width: sliderWidth, height: controlHeight)
            .scaleEffect(isDraggingIntensity ? 1.02 : 1.0)
            .animation(.easeOut(duration: 0.14), value: isDraggingIntensity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Intensity")
            .accessibilityValue("\(Int((viewModel.customTuning.intensity * 100).rounded())) percent")
            .accessibilityAdjustableAction { direction in
                let step = 1.0 / 6.0
                switch direction {
                case .increment:
                    viewModel.updateCustomStudio(intensity: viewModel.customTuning.intensity + step)
                case .decrement:
                    viewModel.updateCustomStudio(intensity: viewModel.customTuning.intensity - step)
                @unknown default:
                    break
                }
            }

            Text("Intensity")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(width: sliderWidth)
    }

    // MARK: - 2D Dot-Matrix XY Pad

    private var xyPadColumn: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Clean")
                Spacer()
                Text("Sharp")
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 2)

            GeometryReader { geo in
                let size = geo.size
                let usableW = max(size.width - padInset * 2, 1)
                let usableH = max(size.height - padInset * 2, 1)
                let puckX = padInset + CGFloat(viewModel.customTuning.padX) * usableW
                let puckY = padInset + CGFloat(1.0 - viewModel.customTuning.padY) * usableH

                ZStack {
                    RoundedRectangle(cornerRadius: 15)
                        .fill(padFill)

                    // Subtle radial spotlight following the puck while dragging.
                    RadialGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.14 : 0.35),
                            .clear
                        ],
                        center: UnitPoint(
                            x: puckX / max(size.width, 1),
                            y: puckY / max(size.height, 1)
                        ),
                        startRadius: 2,
                        endRadius: 96
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                    .opacity(isDraggingPad ? 1.0 : 0.0)
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.8),
                        value: isDraggingPad
                    )
                    .allowsHitTesting(false)

                    // Dot-matrix grid with fixed spacing and drag-activated radial scaling.
                    DotMatrixPadCanvas(
                        puckPosition: CGPoint(x: puckX, y: puckY),
                        padInset: padInset,
                        dotSpacing: dotSpacing,
                        scaleIntensity: isDraggingPad ? 1.0 : 0.0,
                        isDark: colorScheme == .dark
                    )
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.78),
                        value: isDraggingPad
                    )
                    .allowsHitTesting(false)

                    // Draggable tactile puck.
                    Circle()
                        .fill(Color.white)
                        .frame(width: 24, height: 24)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.black.opacity(0.12), lineWidth: 1)
                                .padding(4)
                        )
                        .shadow(color: Color.black.opacity(0.32), radius: 6, y: 2)
                        .scaleEffect(isDraggingPad ? 1.24 : 1.0)
                        .animation(
                            reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.68),
                            value: isDraggingPad
                        )
                        .position(x: puckX, y: puckY)
                        .allowsHitTesting(false)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 15)
                        .strokeBorder(innerBorder, lineWidth: 0.75)
                )
                .contentShape(RoundedRectangle(cornerRadius: 15))
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            isDraggingPad = true
                            let nextX = Double((value.location.x - padInset) / usableW)
                            let nextY = 1.0 - Double((value.location.y - padInset) / usableH)
                            viewModel.updateCustomStudio(padX: nextX, padY: nextY)
                        }
                        .onEnded { _ in
                            isDraggingPad = false
                        }
                )
            }
            .frame(height: controlHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tactile Character Pad")
            .accessibilityValue(viewModel.customWaveformSummary)

            HStack {
                Text("Deep")
                Spacer()
                Text("Resonant")
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 2)
        }
    }

    // MARK: - Live Haptic Waveform Curve

    private func triggerWaveformFlash() {
        guard !reduceMotion else { return }
        withAnimation(.easeOut(duration: 0.08)) {
            isTestingWaveform = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.easeOut(duration: 0.28)) {
                isTestingWaveform = false
            }
        }
    }

    private var hapticWaveformPreview: some View {
        let tuning = viewModel.customTuning
        let pulse = TapticEngine.customPulses(for: tuning).keyDown
        let ladder: [Int32] = [15, 1, 2, 3, 4, 5, 6]

        func normalizedAmplitude(for id: Int32) -> Double {
            guard let idx = ladder.firstIndex(of: id) else { return 0.5 }
            return 0.24 + (Double(idx) / Double(ladder.count - 1)) * 0.76
        }

        let primaryAmp = normalizedAmplitude(for: pulse.primaryID)
        let secondaryAmp = pulse.secondaryID.map { normalizedAmplitude(for: $0) } ?? 0.0
        // Delay maps 8ms..24ms -> 0.16..0.40 of the waveform timeline width.
        let delayFraction = 0.16 + (Double(pulse.secondaryDelayMs - 8) / 16.0) * 0.24

        let strokeColor: Color = colorScheme == .dark ? .white : .primary
        let waveGradient = LinearGradient(
            stops: [
                .init(color: strokeColor.opacity(0.18), location: 0.0),
                .init(color: strokeColor.opacity(0.94), location: 0.18),
                .init(color: strokeColor.opacity(0.9), location: 0.72),
                .init(color: strokeColor.opacity(0.16), location: 1.0)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )

        let shape = HapticWaveformShape(
            primaryAmp: primaryAmp,
            secondaryAmp: secondaryAmp,
            delayFraction: delayFraction,
            padY: tuning.padY
        )

        return ZStack {
            // Subtle baseline hairline.
            Rectangle()
                .fill(colorScheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.1))
                .frame(height: 0.75)

            // Soft glow pass underneath the crisp stroke.
            shape
                .stroke(
                    Color.accentColor.opacity(
                        isTestingWaveform
                            ? (colorScheme == .dark ? 0.85 : 0.5)
                            : (colorScheme == .dark ? 0.5 : 0.26)
                    ),
                    style: StrokeStyle(lineWidth: isTestingWaveform ? 4.0 : 2.8, lineCap: .round, lineJoin: .round)
                )
                .blur(radius: isTestingWaveform ? 4.0 : 3.0)

            // Crisp foreground waveform stroke.
            shape
                .stroke(
                    waveGradient,
                    style: StrokeStyle(lineWidth: 1.85, lineCap: .round, lineJoin: .round)
                )
        }
        .scaleEffect(y: isTestingWaveform ? 1.08 : 1.0)
        .animation(
            reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.8),
            value: primaryAmp
        )
        .animation(
            reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.8),
            value: secondaryAmp
        )
        .animation(
            reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.8),
            value: delayFraction
        )
        .animation(
            reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.82),
            value: tuning.padY
        )
    }

    // MARK: - Adaptive Styling

    private var studioBackground: Color {
        colorScheme == .dark ? Color.white.opacity(0.055) : Color.black.opacity(0.045)
    }

    private var studioBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.1)
    }

    private var trackFill: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.12)
    }

    private var padFill: Color {
        colorScheme == .dark ? Color.white.opacity(0.045) : Color.black.opacity(0.05)
    }

    private var innerBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.09)
    }

    private var sliderFill: Color {
        Color.white
    }

    private var sliderIconColor: Color {
        Color.black.opacity(0.62)
    }
}

/// Animatable damped LRA waveform shape that smoothly interpolates amplitude, echo delay, and resonance.
private struct HapticWaveformShape: Shape {
    var primaryAmp: Double
    var secondaryAmp: Double
    var delayFraction: Double
    var padY: Double

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get {
            AnimatablePair(
                AnimatablePair(primaryAmp, secondaryAmp),
                AnimatablePair(delayFraction, padY)
            )
        }
        set {
            primaryAmp = newValue.first.first
            secondaryAmp = newValue.first.second
            delayFraction = newValue.second.first
            padY = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let midY = rect.midY
        let maxHalfHeight = (rect.height / 2) - 2.5
        let primaryOnset = 0.10
        let secondaryOnset = primaryOnset + delayFraction

        let omega = 54.0 + padY * 36.0
        let decay = 7.5 + padY * 8.0
        let peakComp = exp(decay * (Double.pi / (2.0 * omega)))

        func lraResponse(at t: Double, onset: Double, amplitude: Double) -> Double {
            guard amplitude > 0.001, t >= onset else { return 0 }
            let dt = t - onset
            let attack = 1.0 - exp(-dt * 140.0)
            return amplitude * peakComp * attack * sin(omega * dt) * exp(-decay * dt)
        }

        var path = Path()
        let steps = max(Int(rect.width), 1)
        for i in 0...steps {
            let x = rect.minX + CGFloat(i)
            let t = Double(CGFloat(i) / max(rect.width, 1))
            let sample = lraResponse(at: t, onset: primaryOnset, amplitude: primaryAmp)
                + lraResponse(at: t, onset: secondaryOnset, amplitude: secondaryAmp)
            let clamped = min(max(sample, -1.0), 1.0)
            let y = midY - CGFloat(clamped) * maxHalfHeight

            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        return path
    }
}

/// Fixed-spacing dot-matrix canvas that smoothly blooms dot sizes around the knob only while dragging.
private struct DotMatrixPadCanvas: View, Animatable {
    let puckPosition: CGPoint
    let padInset: CGFloat
    let dotSpacing: CGFloat
    var scaleIntensity: Double
    let isDark: Bool

    var animatableData: Double {
        get { scaleIntensity }
        set { scaleIntensity = newValue }
    }

    var body: some View {
        Canvas { context, canvasSize in
            let centerX = canvasSize.width / 2
            let centerY = canvasSize.height / 2
            let halfCols = max(1, Int(floor((centerX - padInset) / dotSpacing)))
            let halfRows = max(1, Int(floor((centerY - padInset) / dotSpacing)))
            let activeCol = min(max(Int(((puckPosition.x - centerX) / dotSpacing).rounded()), -halfCols), halfCols)
            let activeRow = min(max(Int(((puckPosition.y - centerY) / dotSpacing).rounded()), -halfRows), halfRows)
            let influenceRadius: CGFloat = 96

            for row in -halfRows...halfRows {
                let y = centerY + CGFloat(row) * dotSpacing
                for col in -halfCols...halfCols {
                    let x = centerX + CGFloat(col) * dotSpacing
                    let isCenter = (col == 0 && row == 0)
                    let isActiveAxis = (col == activeCol || row == activeRow)
                    let dist = hypot(x - puckPosition.x, y - puckPosition.y)
                    let normalizedDist = min(1.0, Double(dist / influenceRadius))
                    let smoothFalloff = pow(0.5 * (1.0 + cos(normalizedDist * .pi)), 1.35)

                    if isCenter {
                        let ringRadius: CGFloat = 4.5
                        let ringRect = CGRect(
                            x: x - ringRadius,
                            y: y - ringRadius,
                            width: ringRadius * 2,
                            height: ringRadius * 2
                        )
                        let ringAlpha: Double = isActiveAxis ? 0.55 : 0.34
                        let ringColor: Color = isDark
                            ? Color.white.opacity(ringAlpha)
                            : Color.black.opacity(ringAlpha * 0.72)
                        context.stroke(Path(ellipseIn: ringRect), with: .color(ringColor), lineWidth: 1.25)
                        continue
                    }

                    let baseAlpha: Double = isActiveAxis ? 0.54 : 0.17
                    let alpha = min(0.95, baseAlpha + smoothFalloff * 0.72 * scaleIntensity)
                    let baseRadius: CGFloat = isActiveAxis ? 1.85 : 1.45
                    let radius = baseRadius + CGFloat(smoothFalloff * scaleIntensity) * 5.8
                    let rect = CGRect(
                        x: x - radius,
                        y: y - radius,
                        width: radius * 2,
                        height: radius * 2
                    )
                    let dotColor: Color = isDark
                        ? Color.white.opacity(alpha)
                        : Color.black.opacity(alpha * 0.72)
                    context.fill(Path(ellipseIn: rect), with: .color(dotColor))
                }
            }
        }
    }
}
