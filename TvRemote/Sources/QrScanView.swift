import SwiftUI
import AVFoundation
import AudioToolbox

// MARK: - 扫码连接（扫描平板控制台上的 tvenv:// 二维码）

struct QrScanView: UIViewControllerRepresentable {
    var onScan: (String) -> Void

    func makeUIViewController(context: Context) -> QrScanViewController {
        let vc = QrScanViewController()
        vc.onScan = onScan
        return vc
    }

    func updateUIViewController(_ uiViewController: QrScanViewController, context: Context) {}
}

final class QrScanViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onScan: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var hintLabel: UILabel?
    private var lastFired = Date.distantPast

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let hint = UILabel()
        hint.numberOfLines = 0
        hint.textAlignment = .center
        hint.textColor = .white
        hint.font = .systemFont(ofSize: 14)
        hint.text = "对准平板控制台上的连接二维码…\n识别到 tvenv:// 地址后自动连接"
        hint.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hint)
        hintLabel = hint
        NSLayoutConstraint.activate([
            hint.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            hint.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            hint.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24),
        ])

        AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
            DispatchQueue.main.async {
                if granted {
                    self?.setupCamera()
                } else {
                    self?.hintLabel?.text = "没有相机权限：请到「设置 → TV 遥控器」打开相机权限，或改用手动输入 IP"
                }
            }
        }
    }

    private func setupCamera() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else {
            hintLabel?.text = "无法访问摄像头"
            return
        }
        session.beginConfiguration()
        if session.canAddInput(input) { session.addInput(input) }
        let output = AVCaptureMetadataOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            let types: [AVMetadataObject.ObjectType] = [.qr]
            output.metadataObjectTypes = types.filter { output.availableMetadataObjectTypes.contains($0) }
        }
        session.commitConfiguration()

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.insertSublayer(layer, at: 0)
        previewLayer = layer

        DispatchQueue.global(qos: .userInitiated).async { [session] in
            if !session.isRunning { session.startRunning() }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        DispatchQueue.global(qos: .userInitiated).async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard Date().timeIntervalSince(lastFired) > 1.2 else { return }
        guard let obj = metadataObjects.compactMap({ $0 as? AVMetadataMachineReadableCodeObject }).first,
              obj.type == .qr, let text = obj.stringValue, !text.isEmpty else { return }
        guard text.lowercased().contains("tvenv") || text.contains(":") else { return }
        lastFired = Date()
        AudioServicesPlaySystemSound(SystemSoundID(1057))
        let cb = onScan
        cb?(text)
    }
}
