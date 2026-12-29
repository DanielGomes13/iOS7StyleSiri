import UIKit

final class SiriWaveformView: UIView {
    
    // Controls wave height (0.0 = flat line, 1.0 = max amplitude)
    var amplitude: CGFloat = 0.05
    
    private var phase: CGFloat = 0.0
    private var displayLink: CADisplayLink?
    
    // iOS 7 Siri signature colors
    private let waveColors: [UIColor] = [
        UIColor(red: 0.15, green: 0.85, blue: 0.95, alpha: 0.8), // Cyan
        UIColor(red: 0.95, green: 0.20, blue: 0.65, alpha: 0.8), // Magenta
        UIColor(red: 0.25, green: 0.95, blue: 0.55, alpha: 0.8)  // Mint Green
    ]
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        startAnimating()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    func startAnimating() {
        displayLink?.invalidate()
        displayLink = CADisplayLink(target: self, selector: #selector(updateWave))
        displayLink?.add(to: .main, forMode: .common)
    }
    
    func stopAnimating() {
        displayLink?.invalidate()
        displayLink = nil
    }
    
    @objc private func updateWave() {
        phase -= 0.12 // Speed of horizontal wave movement
        // Smoothly decay amplitude back to idle hum
        amplitude = max(0.05, amplitude * 0.90)
        setNeedsDisplay()
    }
    
    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.setBlendMode(.screen) // Creates the glowing white overlap
        
        let midY = rect.height / 2.0
        let width = rect.width
        
        for (index, color) in waveColors.enumerated() {
            let path = UIBezierPath()
            let frequency = 1.5 + CGFloat(index) * 0.4
            let phaseOffset = CGFloat(index) * 1.2
            let waveMultiplier = 1.0 - (CGFloat(index) * 0.2)
            
            for x in stride(from: 0, through: width, by: 2) {
                let relativeX = x / width
                // Taper edges to 0 so the line stays anchored on left and right
                let envelope = sin(relativeX * .pi)
                let sine = sin((relativeX * frequency * .pi * 2) + phase + phaseOffset)
                let y = midY + (sine * envelope * midY * amplitude * waveMultiplier)
                
                if x == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
            
            color.setStroke()
            path.lineWidth = 2.5
            path.stroke()
        }
    }
}