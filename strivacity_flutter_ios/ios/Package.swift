// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "strivacity_flutter_ios",
    platforms: [
        .iOS("13.0"),
    ],
    products: [
        .library(name: "strivacity-flutter-ios", targets: ["strivacity_flutter_ios"]),
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "./FlutterFramework"),
    ],
    targets: [
        .target(
            name: "strivacity_flutter_ios",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
            ],
            path: "strivacity_flutter_ios/Sources/strivacity_flutter_ios",
            resources: [
                .process("PrivacyInfo.xcprivacy"),
            ]
        ),
    ]
)
