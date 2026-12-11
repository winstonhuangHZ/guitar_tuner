import GuitarTunerKit
import SwiftUI

/// Fretboard diagram for one shape.
///
/// Strings run left (lowest) to right (highest) and the dots show which fret to press.
/// `stringVerdicts` colours each string while the practice mode listens, which is the
/// feedback a learner actually needs: not "the chord is wrong" but "this string is".
public struct ChordDiagramView: View {
    @AppStorage("leftHandedDiagrams") private var leftHanded = false
    public var voicing: ChordVoicing
    /// Optional per-string feedback, indexed like `voicing.frets`.
    public var stringVerdicts: [ChordEvaluation.Verdict?]
    public var revealsName: Bool
    public var showsFretNumbers: Bool
    public var fingerNumbers: [Int?]?
    public var barres: [ChordFingering.Barre]

    public init(
        voicing: ChordVoicing,
        stringVerdicts: [ChordEvaluation.Verdict?] = [],
        showsFretNumbers: Bool = false,
        revealsName: Bool = true,
        fingerNumbers: [Int?]? = nil,
        barres: [ChordFingering.Barre] = []
    ) {
        self.voicing = voicing
        self.stringVerdicts = stringVerdicts
        self.showsFretNumbers = showsFretNumbers
        self.revealsName = revealsName
        self.fingerNumbers = fingerNumbers
        self.barres = barres
    }

    private let topInset: CGFloat = 30
    private let sideInset: CGFloat = 28
    private let labelHeight: CGFloat = 26
    private var stringCount: Int { voicing.frets.count }
    private var fretCount: Int { 5 }

    public var body: some View {
        Canvas { context, size in
            draw(in: context, size: size)
        }
        .aspectRatio(0.85, contentMode: .fit)
        .frame(maxWidth: 240)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription)
    }

    private var accessibilityDescription: String {
        let strings = voicing.frets.enumerated().map { index, fret in
            let position: String
            if let fret {
                position = fret == 0 ? "open" : "fret \(fret)"
            } else {
                position = "muted"
            }
            return "string \(stringCount - index), \(position)"
        }.joined(separator: ", ")
        return revealsName ? "\(voicing.detailedName), \(strings)" : strings
    }

    private func draw(in context: GraphicsContext, size: CGSize) {
        let gridWidth = size.width - sideInset * 2
        let gridHeight = size.height - topInset - labelHeight
        guard gridWidth > 0, gridHeight > 0, stringCount > 1 else { return }

        let spacing = gridWidth / CGFloat(stringCount - 1)
        let fretHeight = gridHeight / CGFloat(fretCount)
        let nutY = topInset
        let left = sideInset

        func xPosition(_ index: Int) -> CGFloat {
            left + CGFloat(leftHanded ? stringCount - 1 - index : index) * spacing
        }

        // Frets.
        for fret in 0...fretCount {
            let y = nutY + CGFloat(fret) * fretHeight
            var line = Path()
            line.move(to: CGPoint(x: left, y: y))
            line.addLine(to: CGPoint(x: left + gridWidth, y: y))
            let isNut = fret == 0 && voicing.baseFret <= 1
            context.stroke(
                line,
                with: .color(Color.primary.opacity(isNut ? 0.75 : 0.22)),
                lineWidth: isNut ? 5 : 1
            )
        }

        // Strings.
        for string in 0..<stringCount {
            let x = left + CGFloat(string) * spacing
            var line = Path()
            line.move(to: CGPoint(x: x, y: nutY))
            line.addLine(to: CGPoint(x: x, y: nutY + gridHeight))
            context.stroke(line, with: .color(Color.primary.opacity(0.35)), lineWidth: 1.5)
        }

        // Base fret marker, e.g. "3fr".
        if voicing.baseFret > 1 {
            let text = Text("\(voicing.baseFret)")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Color.primary.opacity(0.5))
            context.draw(text, at: CGPoint(x: left - 12, y: nutY + fretHeight / 2), anchor: .center)
        }

        // Draw the finger's span behind the individual notes.
        for barre in barres where barre.firstString >= 0 && barre.lastString < stringCount {
            let relativeFret = barre.fret - voicing.baseFret + 1
            guard (1...fretCount).contains(relativeFret) else { continue }
            let y = nutY + (CGFloat(relativeFret) - 0.5) * fretHeight
            var path = Path()
            path.move(to: CGPoint(x: xPosition(barre.firstString), y: y))
            path.addLine(to: CGPoint(x: xPosition(barre.lastString), y: y))
            context.stroke(path, with: .color(Color.primary.opacity(0.78)),
                           style: StrokeStyle(lineWidth: min(spacing, fretHeight) * 0.58, lineCap: .round))
        }

        // Dots, open and muted markers.
        for (index, fret) in voicing.frets.enumerated() {
            let x = xPosition(index)
            let verdict = index < stringVerdicts.count ? stringVerdicts[index] : nil
            let tone = color(for: verdict)

            guard let fret else {
                context.draw(
                    Text("×")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.45)),
                    at: CGPoint(x: x, y: nutY - 13),
                    anchor: .center
                )
                continue
            }

            if fret == 0 {
                var circle = Path()
                circle.addEllipse(in: CGRect(x: x - 5, y: nutY - 18, width: 10, height: 10))
                context.stroke(circle, with: .color(tone), lineWidth: 1.6)
                continue
            }

            let relativeFret = fret - voicing.baseFret + 1
            let y = nutY + (CGFloat(relativeFret) - 0.5) * fretHeight
            guard (1...fretCount).contains(relativeFret) else { continue }
            let radius = min(spacing, fretHeight) * 0.31
            let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: dot), with: .color(tone))

            if let label = fingerNumbers.flatMap({ index < $0.count ? $0[index] : nil }) ?? (showsFretNumbers ? fret : nil) {
                context.draw(
                    Text("\(label)")
                        .font(.system(size: radius * 1.1, weight: .semibold, design: .rounded))
                        .foregroundStyle(TunerTheme.onAccent),
                    at: CGPoint(x: x, y: y),
                    anchor: .center
                )
            }
        }

        guard revealsName else { return }

        // String labels under the grid.
        for index in 0..<stringCount {
            let x = xPosition(index)
            guard let note = voicing.note(forStringIndex: index) else {
                context.draw(
                    Text("—")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.primary.opacity(0.3)),
                    at: CGPoint(x: x, y: size.height - labelHeight / 2),
                    anchor: .center
                )
                continue
            }
            context.draw(
                Text(note.description())
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.primary.opacity(0.45)),
                at: CGPoint(x: x, y: size.height - labelHeight / 2),
                anchor: .center
            )
        }
    }

    /// Dark when there is no feedback, otherwise the same colours the tuner uses.
    private func color(for verdict: ChordEvaluation.Verdict?) -> Color {
        switch verdict {
        case .correct: TunerTheme.inTune
        case .weak: TunerTheme.sharp
        case .missing: TunerTheme.sharp
        case .unexpected: Color.primary.opacity(0.65)
        case nil: Color.primary.opacity(0.78)
        }
    }
}
