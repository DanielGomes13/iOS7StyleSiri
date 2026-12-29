import UIKit
import Speech
import AVFoundation

final class SiriViewController: UIViewController {
    
    // MARK: - UI Elements
    private let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
    private let waveformView = SiriWaveformView()
    
    private let responseLabel: UILabel = {
        let label = UILabel()
        label.text = "What can I help you with?"
        label.font = UIFont(name: "HelveticaNeue-UltraLight", size: 32) ?? .systemFont(ofSize: 32, weight: .ultraLight)
        label.textColor = .white
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()
    
    private let userQueryLabel: UILabel = {
        let label = UILabel()
        label.text = ""
        label.font = UIFont(name: "HelveticaNeue-Light", size: 22) ?? .systemFont(ofSize: 22, weight: .light)
        label.textColor = UIColor.white.withAlphaComponent(0.75)
        label.textAlignment = .right
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()
    
    private let micTriggerButton: UIButton = {
        let button = UIButton(type: .system)
        button.backgroundColor = .clear
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }()
    
    // MARK: - Audio & Speech Engines
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private var silenceTimer: Timer?
    
    // MARK: - Lifecycle
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        requestPermissions()
    }
    
    private func setupUI() {
        // Simulated background wallpaper gradient so blur is visible
        view.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.22, alpha: 1.0)
        
        blurView.frame = view.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(blurView)
        
        waveformView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(responseLabel)
        view.addSubview(userQueryLabel)
        view.addSubview(waveformView)
        view.addSubview(micTriggerButton)
        
        micTriggerButton.addTarget(self, action: #selector(toggleListening), for: .touchUpInside)
        
        NSLayoutConstraint.activate([
            responseLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 40),
            responseLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            responseLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            
            userQueryLabel.topAnchor.constraint(equalTo: responseLabel.bottomAnchor, constant: 24),
            userQueryLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            userQueryLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            
            waveformView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            waveformView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            waveformView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            waveformView.heightAnchor.constraint(equalToConstant: 100),
            
            // Invisible tap area over the waveform to start/stop listening
            micTriggerButton.topAnchor.constraint(equalTo: waveformView.topAnchor),
            micTriggerButton.bottomAnchor.constraint(equalTo: waveformView.bottomAnchor),
            micTriggerButton.leadingAnchor.constraint(equalTo: waveformView.leadingAnchor),
            micTriggerButton.trailingAnchor.constraint(equalTo: waveformView.trailingAnchor)
        ])
    }
    
    private func requestPermissions() {
        SFSpeechRecognizer.requestAuthorization { _ in }
        AVAudioApplication.requestRecordPermission { _ in }
    }
    
    // MARK: - Listening Pipeline
    @objc private func toggleListening() {
        if audioEngine.isRunning {
            stopListening()
        } else {
            startListening()
        }
    }
    
    private func startListening() {
        synthesizer.stopSpeaking(at: .immediate)
        recognitionTask?.cancel()
        recognitionTask = nil
        
        let audioSession = AVAudioSession.sharedInstance()
        try? audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
        try? audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else { return }
        recognitionRequest.shouldReportPartialResults = true
        
        userQueryLabel.text = ""
        
        recognitionTask = speechRecognizer?.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            guard let self = self else { return }
            
            if let result = result {
                let spokenText = result.bestTranscription.formattedString
                self.userQueryLabel.text = "“\(spokenText)”"
                self.resetSilenceTimer(with: spokenText)
            }
            
            if error != nil || (result?.isFinal ?? false) {
                self.stopListening()
            }
        }
        
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
            self?.updateWaveformAmplitude(from: buffer)
        }
        
        audioEngine.prepare()
        try? audioEngine.start()
    }
    
    private func stopListening() {
        silenceTimer?.invalidate()
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        waveformView.amplitude = 0.05
    }
    
    // Calculate microphone volume (RMS) to drive the wave height
    private func updateWaveformAmplitude(from buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData?[0] else { return }
        let frameLength = Int(buffer.frameLength)
        var sum: Float = 0
        for i in 0..<frameLength {
            sum += channelData[i] * channelData[i]
        }
        let rms = sqrt(sum / Float(frameLength))
        let scaledAmplitude = CGFloat(min(max(rms * 8.0, 0.05), 1.0))
        
        DispatchQueue.main.async {
            self.waveformView.amplitude = scaledAmplitude
        }
    }
    
    // Auto-submit query after 1.5 seconds of silence
    private func resetSilenceTimer(with finalQuery: String) {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            self?.stopListening()
            self?.handleCommand(finalQuery)
        }
    }
    
    // MARK: - Command Router & Voice Output
    private func handleCommand(_ query: String) {
        let lowercased = query.lowercased()
        
        if lowercased.contains("time") {
            let formatter = DateFormatter()
            formatter.timeStyle = .short
            respond(with: "It is \(formatter.string(from: Date())).")
        } else if lowercased.contains("open youtube") {
            respond(with: "Opening YouTube...")
            if let url = URL(string: "https://youtube.com") {
                UIApplication.shared.open(url)
            }
        } else {
            // Plug in an LLM API call (e.g., Gemini API) here for general questions
            respond(with: "I heard you say: \(query)")
        }
    }
    
    private func respond(with text: String) {
        responseLabel.text = text
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.50
        synthesizer.speak(utterance)
    }
}