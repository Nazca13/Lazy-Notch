import SwiftUI

struct NotchShape: Shape {
    var topEarRadius: CGFloat
    var bottomCornerRadius: CGFloat
    var detachProgress: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get {
            AnimatablePair(AnimatablePair(topEarRadius, bottomCornerRadius), detachProgress)
        }
        set {
            topEarRadius = newValue.first.first
            bottomCornerRadius = newValue.first.second
            detachProgress = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let clampedDetach = max(0, min(1, detachProgress))
        let ear = max(0, min(topEarRadius * (1.0 - clampedDetach), min(rect.width * 0.25, rect.height * 0.45)))
        let bottomR = max(0, min(bottomCornerRadius, min((rect.width - ear * 2) * 0.5, rect.height * 0.5)))
        let topR = bottomR * clampedDetach

        var path = Path()

        // Start at top-left edge
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))

        if ear > 0.25 {
            // Concave top-left ear flaring into Menu Bar
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + ear, y: rect.minY + ear),
                control: CGPoint(x: rect.minX + ear, y: rect.minY)
            )
            // Left vertical side down to bottom corner
            path.addLine(to: CGPoint(x: rect.minX + ear, y: rect.maxY - bottomR))
            // Bottom-left rounded corner
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + ear + bottomR, y: rect.maxY),
                control: CGPoint(x: rect.minX + ear, y: rect.maxY)
            )
            // Bottom edge
            path.addLine(to: CGPoint(x: rect.maxX - ear - bottomR, y: rect.maxY))
            // Bottom-right rounded corner
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bottomR),
                control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
            )
            // Right vertical side up to ear
            path.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear))
            // Concave top-right ear flaring into Menu Bar
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY),
                control: CGPoint(x: rect.maxX - ear, y: rect.minY)
            )
            path.closeSubpath()
        } else {
            // Smooth floating capsule pill when detached from the top Menu Bar
            let safeTopR = min(topR, min(rect.width * 0.5, rect.height * 0.5))
            let safeBottomR = min(bottomR, min(rect.width * 0.5, rect.height * 0.5))

            path.move(to: CGPoint(x: rect.minX + safeTopR, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - safeTopR, y: rect.minY))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.minY + safeTopR),
                control: CGPoint(x: rect.maxX, y: rect.minY)
            )
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - safeBottomR))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX - safeBottomR, y: rect.maxY),
                control: CGPoint(x: rect.maxX, y: rect.maxY)
            )
            path.addLine(to: CGPoint(x: rect.minX + safeBottomR, y: rect.maxY))
            path.addQuadCurve(
                to: CGPoint(x: rect.minX, y: rect.maxY - safeBottomR),
                control: CGPoint(x: rect.minX, y: rect.maxY)
            )
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + safeTopR))
            path.addQuadCurve(
                to: CGPoint(x: rect.minX + safeTopR, y: rect.minY),
                control: CGPoint(x: rect.minX, y: rect.minY)
            )
            path.closeSubpath()
        }

        return path
    }
}
