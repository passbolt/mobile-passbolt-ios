// swift-tools-version:6.0

import PackageDescription

let package = Package(
  name: "PassboltPackage",
  defaultLocalization: "en",
  platforms: [.iOS(.v17)],
  products: [
    // MARK: - Legacy
    .library(
      name: "AccountSetup",
      targets: ["AccountSetup"]
    ),
    .library(
      name: "Crypto",
      targets: ["Crypto"]
    ),
    .library(
      name: "NFC",
      targets: ["NFC"]
    ),
    .library(
      name: "Shared",
      targets: ["Shared"]
    ),
    .library(
      name: "SharedUIComponents",
      targets: ["SharedUIComponents"]
    ),
    // MARK: - Entrypoints
    .library(
      name: "PassboltApp",
      targets: ["PassboltApp"]
    ),
    .library(
      name: "PassboltExtension",
      targets: ["PassboltExtension"]
    ),
    // MARK: - Base
    .library(
      name: "Commons",
      targets: ["Commons"]
    ),
    .library(
      name: "CommonModels",
      targets: ["CommonModels"]
    ),
    .library(
      name: "Localization",
      targets: ["Localization"]
    ),
    .library(
      name: "Features",
      targets: ["Features"]
    ),
    .library(
      name: "FeatureScopes",
      targets: ["FeatureScopes"]
    ),
    .library(
      name: "Display",
      targets: ["Display"]
    ),
    .library(
      name: "UICommons",
      targets: ["UICommons"]
    ),
    .library(
      name: "OSFeatures",
      targets: ["OSFeatures"]
    ),
    // MARK: - Modules
    .library(
      name: "PassboltAccounts",
      targets: ["PassboltAccounts"]
    ),
    .library(
      name: "PassboltAccountSetup",
      targets: ["PassboltAccountSetup"]
    ),
    .library(
      name: "PassboltSession",
      targets: ["PassboltSession"]
    ),
    .library(
      name: "PassboltSessionData",
      targets: ["PassboltSessionData"]
    ),
    .library(
      name: "PassboltMetadata",
      targets: ["PassboltMetadata"]
    ),
    .library(
      name: "PassboltNetworkOperations",
      targets: ["PassboltNetworkOperations"]
    ),
    .library(
      name: "PassboltDatabaseOperations",
      targets: ["PassboltDatabaseOperations"]
    ),
    .library(
      name: "PassboltUsers",
      targets: ["PassboltUsers"]
    ),
    .library(
      name: "PassboltResources",
      targets: ["PassboltResources"]
    ),
    // MARK: - Tests
    .library(
      name: "MockData",
      targets: ["MockData"]
    ),
    .library(
      name: "TestExtensions",
      targets: ["TestExtensions"]
    ),
    .library(
      name: "CoreTest",
      targets: ["CoreTest"]
    ),
  ],
  dependencies: [
    // MARK: - External
    .package(
      url: "https://github.com/miquido/aegithalos.git",
      .upToNextMajor(from: "2.3.1")
    ),
    .package(
      url: "https://github.com/apple/swift-collections.git",
      .upToNextMajor(from: "1.7.4")
    ),
    .package(
      url: "https://github.com/apple/swift-async-algorithms.git",
      .upToNextMinor(from: "0.1.0")
    ),
    .package(
      url: "https://github.com/sqlcipher/SQLCipher.swift.git",
      .upToNextMajor(from: "4.19.0")
    ),
    .package(
      url: "https://github.com/pointfreeco/swift-snapshot-testing.git",
      .upToNextMajor(from: "1.19.7")
    ),
  ],
  targets: [
    // MARK: - Legacy
    .target(
      name: "Crypto",
      dependencies: [
        "CommonModels",
        "Commons",
        "Gopenpgp",
        "OSFeatures",
        "Features",
        "FeatureScopes",
      ],
      resources: [
        .process("Resources/eff_large_wordlist.txt")
      ]
    ),
    .testTarget(
      name: "CryptoTests",
      dependencies: [
        "Crypto",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .target(
      name: "NFC",
      dependencies: [
        "Commons",
        "CommonModels",
        "Features",
        "FeatureScopes",
      ]
    ),
    .testTarget(
      name: "NFCTests",
      dependencies: [
        "NFC",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .target(
      name: "Shared",
      dependencies: [
        "CommonModels",
        "Commons",
        "Crypto",
        "DatabaseOperations",
        "NetworkOperations",
        "OSFeatures",
        "Features",
        "FeatureScopes",
        "Accounts",
        "Session",
        "SessionData",
      ]
    ),
    .target(
      name: "SharedUIComponents",
      dependencies: [
        "Shared",
        "Accounts",
        "AccountSetup",
        "CommonModels",
        "Resources",
        "Display",
        "Session",
        "SessionData",
        "FeatureScopes",
        "Metadata",
      ]
    ),
    // MARK: - Entrypoints
    .target(
      name: "PassboltApp",
      dependencies: [
        "Shared",
        "SharedUIComponents",
        "NFC",
        "Crypto",
        // Base
        "Commons",
        "CommonModels",
        "Localization",
        "Features",
        "FeatureScopes",
        "Display",
        "UICommons",
        "OSFeatures",
        // Modules
        "PassboltAccounts",
        "PassboltAccountSetup",
        "PassboltSession",
        "PassboltSessionData",
        "PassboltNetworkOperations",
        "PassboltDatabaseOperations",
        "PassboltUsers",
        "PassboltResources",
        "PassboltMetadata",
      ]
    ),
    .target(
      name: "PassboltExtension",
      dependencies: [
        "Shared",
        "SharedUIComponents",
        "NFC",
        "Crypto",
        // Base
        "Commons",
        "CommonModels",
        "Localization",
        "Features",
        "FeatureScopes",
        "Display",
        "UICommons",
        "OSFeatures",
        // Modules
        "PassboltAccounts",
        "PassboltSession",
        "PassboltSessionData",
        "PassboltNetworkOperations",
        "PassboltDatabaseOperations",
        "PassboltUsers",
        "PassboltResources",
        "PassboltMetadata",
      ]
    ),
    // MARK: - Base
    .target(
      name: "Commons",
      dependencies: [
        // Base
        "Localization",
        // External
        .product(
          name: "OrderedCollections",
          package: "swift-collections"
        ),
        .product(
          name: "AsyncAlgorithms",
          package: "swift-async-algorithms"
        ),
      ]
    ),
    .target(
      name: "CommonModels",
      dependencies: [
        // Base
        "Commons"
      ]
    ),
    .target(
      name: "Localization",
      dependencies: []
    ),
    .target(
      name: "Features",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
      ]
    ),
    .target(
      name: "FeatureScopes",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "Resources",
        "DatabaseOperations",
      ]
    ),
    .target(
      name: "Display",
      dependencies: [
        // Base
        "Commons",
        "Features",
        "FeatureScopes",
        "UICommons",
      ]
    ),
    .target(
      name: "UICommons",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Crypto",
        // Modules
        "Accounts",
        "Users",
        "Resources",
        // External
        .product(
          name: "AegithalosCocoa",
          package: "Aegithalos"
        ),
      ],
      resources: [
        .process("Fonts/Inconsolata Bold.ttf"),
        .process("Fonts/Inconsolata SemiBold.ttf"),
        .process("Fonts/Inconsolata Regular.ttf"),
        .process("Fonts/Inconsolata Light.ttf"),
        .process("Fonts/Inter Black.otf"),
        .process("Fonts/Inter Bold.otf"),
        .process("Fonts/Inter Extra Light.otf"),
        .process("Fonts/Inter Light.otf"),
        .process("Fonts/Inter Medium.otf"),
        .process("Fonts/Inter Regular.otf"),
        .process("Fonts/Inter Semi Bold.otf"),
        .process("Fonts/Inter Thin.otf"),
        .process("Fonts/Inter Italic.otf"),
        .process("Fonts/Inter Light Italic.otf"),
        .process("Fonts/Obfuscation Regular.otf"),
      ]
    ),
    .target(
      name: "Database",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        // Vendor
        .product(name: "SQLCipher", package: "SQLCipher.swift"),
      ],
      swiftSettings: [
        // The official SQLCipher xcframework guards sqlite3_key() behind SQLITE_HAS_CODEC;
        // pass it to the Clang importer so the codec symbols are visible from Swift.
        .unsafeFlags(["-Xcc", "-DSQLITE_HAS_CODEC"])
      ]
    ),
    .target(
      name: "Metadata",
      dependencies: [
        "CommonModels",
        "Commons",
        "Features",
      ]
    ),
    .target(
      name: "PassboltMetadata",
      dependencies: [
        // Base
        "Crypto",
        // Modules
        "NetworkOperations",
        "Metadata",
        "Users",
      ]
    ),
    .testTarget(
      name: "PassboltMetadataTests",
      dependencies: [
        "CoreTest",
        "TestExtensions",
        "PassboltMetadata",
      ]
    ),
    // MARK: - Vendor
    .binaryTarget(
      name: "Gopenpgp",
      path: "./Vendor/Frameworks/Gopenpgp.xcframework"
    ),
    .target(
      name: "OSFeatures",
      dependencies: [
        // Base
        "Commons",
        "Features",
        "FeatureScopes",
        // External
        .product(
          name: "Aegithalos",
          package: "Aegithalos"
        ),
      ]
    ),
    // MARK: - Modules
    .target(
      name: "Accounts",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
      ]
    ),
    .target(
      name: "PassboltAccounts",
      dependencies: [
        // Legacy
        "Crypto",
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "FeatureScopes",
        // Modules
        "Accounts",
        "Session",
        "NetworkOperations",
        "DatabaseOperations",
      ]
    ),
    .target(
      name: "AccountSetup",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
        // Modules
        "Accounts",
      ]
    ),
    .target(
      name: "PassboltAccountSetup",
      dependencies: [
        // Legacy
        "Crypto",
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "FeatureScopes",
        "OSFeatures",
        // Modules
        "Accounts",
        "AccountSetup",
        "NetworkOperations",
        "DatabaseOperations",
        "Session",
      ]
    ),
    .target(
      name: "Session",
      dependencies: [
        // Legacy
        "Crypto",
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "Database",
        // Modules
        "Accounts",
        // External
        .product(
          name: "Aegithalos",
          package: "Aegithalos"
        ),
      ]
    ),
    .target(
      name: "PassboltSession",
      dependencies: [
        // Legacy
        "Crypto",
        "NFC",
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "FeatureScopes",
        "Database",
        "OSFeatures",
        // Modules
        "Accounts",
        "Session",
        "SessionData",
        "DatabaseOperations",
        "NetworkOperations",
      ]
    ),
    .target(
      name: "NetworkOperations",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
        // Modules
        "Accounts",
        "Session",
        // External
        .product(
          name: "Aegithalos",
          package: "Aegithalos"
        ),
      ]
    ),
    .target(
      name: "PassboltNetworkOperations",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "FeatureScopes",
        "OSFeatures",
        // Modules
        "Accounts",
        "Session",
        "NetworkOperations",
        "Metadata",
      ]
    ),
    .target(
      name: "DatabaseOperations",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "Database",
        // Modules
        "Accounts",
      ]
    ),
    .target(
      name: "PassboltDatabaseOperations",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "FeatureScopes",
        "Database",
        "OSFeatures",
        // Modules
        "Accounts",
        "Session",
        "DatabaseOperations",
      ]
    ),
    .target(
      name: "SessionData",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
      ]
    ),
    .target(
      name: "PassboltSessionData",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "FeatureScopes",
        "Database",
        // Modules
        "Accounts",
        "Session",
        "DatabaseOperations",
        "NetworkOperations",
        "Users",
        "Resources",
        "SessionData",
        "Metadata",
      ]
    ),
    .target(
      name: "Users",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
      ]
    ),
    .target(
      name: "PassboltUsers",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Crypto",
        "Features",
        "FeatureScopes",
        // Modules
        "Accounts",
        "Session",
        "SessionData",
        "DatabaseOperations",
        "NetworkOperations",
        "Users",
      ]
    ),
    .target(
      name: "Resources",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
      ]
    ),
    .target(
      name: "PassboltResources",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "FeatureScopes",
        // Modules
        "Accounts",
        "Crypto",
        "Session",
        "SessionData",
        "DatabaseOperations",
        "NetworkOperations",
        "Users",
        "Resources",
        "Metadata",
      ]
    ),
    // MARK: - Tests
    .target(
      name: "MockData",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        // Modules
        "PassboltAccounts",
        "PassboltAccountSetup",
        "PassboltApp",
        "PassboltDatabaseOperations",
        "PassboltExtension",
        "PassboltNetworkOperations",
        "PassboltResources",
        "PassboltSession",
        "PassboltSessionData",
        "PassboltUsers",
      ],
      resources: [
        // Standardized JSON network-response dumps used to drive realistic
        // fixture-based mocking and benchmarks. `.copy` preserves the directory
        // tree so fixtures are addressable by relative path. Large datasets are
        // expected to be provided under `Fixtures/` via a git-lfs submodule.
        .copy("Fixtures")
      ]
    ),
    .target(
      name: "CoreTest",
      dependencies: []
    ),
    .target(
      name: "TestExtensions",
      dependencies: [
        // Base
        "Commons",
        "CommonModels",
        "Features",
        "FeatureScopes",
        "Database",
        "OSFeatures",
        // Modules
        "Accounts",
        "Session",
        "SessionData",
        "Resources",
        "Users",
        "DatabaseOperations",
        "NetworkOperations",
        // Test
        "MockData",
        "CoreTest",
      ]
    ),
    .testTarget(
      name: "PassboltAppTests",
      dependencies: [
        "PassboltApp",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "PassboltExtensionTests",
      dependencies: [
        "PassboltExtension",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "CommonsTests",
      dependencies: [
        "Commons",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "LocalizationTests",
      dependencies: [
        "Localization"
      ],
      resources: [
        .copy("Fixtures")
      ]
    ),
    .testTarget(
      name: "CommonModelsTests",
      dependencies: [
        "CommonModels",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "FeaturesTests",
      dependencies: [
        "Features",
        "Crypto",
        "DatabaseOperations",
        "SharedUIComponents",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "PassboltAccountsTests",
      dependencies: [
        "PassboltAccounts",
        "DatabaseOperations",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "PassboltAccountSetupTests",
      dependencies: [
        "PassboltAccountSetup",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "PassboltSessionTests",
      dependencies: [
        "PassboltSession",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "PassboltSessionDataTests",
      dependencies: [
        "PassboltSessionData",
        "PassboltNetworkOperations",
        // Integration benchmark: real-container bootstrap of the full refresh stack.
        "Features",
        "Database",
        "Crypto",
        "OSFeatures",
        "PassboltAccounts",
        "PassboltDatabaseOperations",
        "PassboltMetadata",
        "PassboltResources",
        "PassboltSession",
        "PassboltUsers",
        "CoreTest",
        "TestExtensions",
        .product(
          name: "Aegithalos",
          package: "Aegithalos"
        ),
      ]
    ),
    .testTarget(
      name: "PassboltUsersTests",
      dependencies: [
        "PassboltUsers",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "PassboltResourcesTests",
      dependencies: [
        "PassboltResources",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "PassboltNetworkOperationsTests",
      dependencies: [
        "PassboltResources",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "SharedUIComponentsTests",
      dependencies: [
        "SharedUIComponents",
        "Shared",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .testTarget(
      name: "PassboltDatabaseOperationsTests",
      dependencies: [
        "PassboltDatabaseOperations",
        "CoreTest",
        "TestExtensions",
      ]
    ),
    .target(
      name: "SnapshotTestsSupport",
      dependencies: [
        .product(
          name: "SnapshotTesting",
          package: "swift-snapshot-testing"
        )
      ],
      resources: [
        .copy("Snapshots")
      ]
    ),
    // Snapshot coverage is opt-in: a preview is covered when it is listed in one of the
    // registries under `Tests/SnapshotTests/Registry`. See that target's README.
    .testTarget(
      name: "SnapshotTests",
      dependencies: [
        "SnapshotTestsSupport",
        "UICommons",
        "SharedUIComponents",
        "PassboltApp",
        "PassboltExtension",
        "MockData",
        .product(
          name: "SnapshotTesting",
          package: "swift-snapshot-testing"
        ),
      ]
    ),
  ],
  swiftLanguageModes: [.v6]
)
