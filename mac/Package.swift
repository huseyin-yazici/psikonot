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
    targets: [
        .executableTarget(
            name: "Psikonot",
            path: "Sources/Psikonot",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
