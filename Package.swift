// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "coreml-stt",
    platforms: [.macOS(.v14)],
    dependencies: [
        // FluidVoice's fork: the release of FluidAudio does not load Parakeet Mini's split encoder.
        .package(url: "https://github.com/altic-dev/FluidAudio", revision: "eb1e6628998e47022799d305b52c2680d3576801")
    ],
    targets: [
        .target(name: "SpeechPipe", dependencies: [.product(name: "FluidAudio", package: "FluidAudio")]),
        .executableTarget(name: "coreml-stt", dependencies: ["SpeechPipe"]),
        .executableTarget(name: "pipe-check"),
        .testTarget(name: "SpeechPipeTests", dependencies: ["SpeechPipe"]),
    ]
)
