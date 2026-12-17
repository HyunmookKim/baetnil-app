import SwiftUI
import UIKit

// ★ 2026-12-17 #98 사진 대조 — 옛 앱 #tabbar 의 그림 그대로 (svg viewBox 0 0 24 24 · 선 1.9 · 끝과 꺾임 둥글게 · 22px).
//   SF 그림(집 · 돛배 · 배 · 사람들)과 모양이 달랐다. 탭 자리에는 Image 만 들어가므로 선을 그린 그림(템플릿)으로 만든다 — 색은 탭이 칠한다.
//   둥근 선(a 명령)은 옛 svg 의 호를 그대로 셈한 점들로 잇는다 (호 하나에 점 10개 — 22px 에서 구별되지 않는다).
enum TabIcons {
    private typealias P = [(CGFloat, CGFloat)]
    private static let lines: [String: [P]] = [
        "home": [[(3, 10.5), (12, 3), (21, 10.5)], [(5, 10), (5, 20), (19, 20), (19, 10)]],
        "boat": [[(3, 17), (21, 17), (18.5, 21), (5.5, 21), (3, 17)], [(5, 17), (5, 9), (19, 9), (19, 17)], [(12, 9), (12, 3)]],
        "others": [[(2, 18), (22, 18), (20, 21), (4, 21), (2, 18)], [(5, 18), (5, 12), (14, 12), (14, 18)], [(14, 12), (18, 18)], [(9.5, 12), (9.5, 8)]],
        "community": [
            [(17, 21), (17, 19), (16.95, 18.37), (16.8, 17.76), (16.56, 17.18), (16.24, 16.65), (15.83, 16.17), (15.35, 15.76), (14.82, 15.44),
             (14.24, 15.2), (13.63, 15.05), (13, 15), (5, 15), (4.37, 15.05), (3.76, 15.2), (3.18, 15.44), (2.65, 15.76), (2.17, 16.17),
             (1.76, 16.65), (1.44, 17.18), (1.2, 17.76), (1.05, 18.37), (1, 19), (1, 21)],
            [(23, 21), (23, 19), (22.96, 18.47), (22.86, 17.96), (22.69, 17.46), (22.46, 16.99), (22.16, 16.55), (21.81, 16.16), (21.41, 15.81),
             (20.97, 15.52), (20.5, 15.29), (20, 15.13)],
            [(16, 3.13), (16.98, 3.52), (17.82, 4.16), (18.46, 4.99), (18.87, 5.96), (19.01, 7.01), (18.87, 8.05), (18.46, 9.02), (17.82, 9.85),
             (16.98, 10.49), (16, 10.88)],
        ],
    ]

    @MainActor static func image(_ key: String) -> UIImage {
        let side: CGFloat = 22, k = side / 24
        let img = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            UIColor.black.setStroke()
            for pts in lines[key] ?? [] {
                let b = UIBezierPath()
                b.lineWidth = 1.9 * k; b.lineCapStyle = .round; b.lineJoinStyle = .round
                for (i, p) in pts.enumerated() {
                    let q = CGPoint(x: p.0 * k, y: p.1 * k)
                    if i == 0 { b.move(to: q) } else { b.addLine(to: q) }
                }
                b.stroke()
            }
            if key == "community" {   // <circle cx="9" cy="7" r="4"/>
                let c = UIBezierPath(arcCenter: CGPoint(x: 9 * k, y: 7 * k), radius: 4 * k, startAngle: 0, endAngle: .pi * 2, clockwise: true)
                c.lineWidth = 1.9 * k; c.stroke()
            }
        }
        return img.withRenderingMode(.alwaysTemplate)
    }
}
