// swift-tools-version: 6.0
import PackageDescription

// Psikonot Mac kayıt uygulaması. Xcode projesi yerine Swift paketi kullanıyoruz:
// `scripts/build-app.sh` paketi derleyip imzalı bir .app paketine dönüştürür.
// Kodu düzenlemek için bu dosyayı Xcode'da açabilirsiniz (`open Package.swift`).
let package = Package(
    name: "Psikonot",
    platforms: [
        // Tek bir uygulamanın sesini kaydetme (Core Audio process tap) izni 14.4 ile geldi.
        .macOS("14.4"),
    ],
    dependencies: [
        // Cihaz üzerinde Whisper (Core ML / Neural Engine). Ses Mac'ten çıkmadan metne çevrilir.
        .package(url: "https://github.com/argmaxinc/argmax-oss-swift", exact: "1.1.1"),
    ],
    targets: [
        .executableTarget(
            name: "Psikonot",
            dependencies: [
                .product(name: "WhisperKit", package: "argmax-oss-swift"),
                // Tek kaynaklı kayıtlarda (yüz yüze, içe aktarılan dosya) konuşmacıları sesten ayırır.
                .product(name: "SpeakerKit", package: "argmax-oss-swift"),
            ],
            path: "Sources/Psikonot",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
