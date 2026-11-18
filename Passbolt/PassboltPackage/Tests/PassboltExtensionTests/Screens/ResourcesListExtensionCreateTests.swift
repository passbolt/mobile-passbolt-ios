//
// Passbolt - Open source password manager for teams
// Copyright (c) 2021 Passbolt SA
//
// This program is free software: you can redistribute it and/or modify it under the terms of the GNU Affero General
// Public License (AGPL) as published by the Free Software Foundation version 3.
//
// The name "Passbolt" is a registered trademark of Passbolt SA, and Passbolt SA hereby declines to grant a trademark
// license to "Passbolt" pursuant to the GNU Affero General Public License version 3 Section 7(e), without a separate
// agreement with Passbolt SA.
//
// This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License along with this program. If not,
// see GNU Affero General Public License v3 (http://www.gnu.org/licenses/agpl-3.0.html).
//
// @copyright     Copyright (c) Passbolt SA (https://www.passbolt.com)
// @license       https://opensource.org/licenses/AGPL-3.0 AGPL License
// @link          https://www.passbolt.com Passbolt (tm)
// @since         v1.0
//

import Metadata
import TestExtensions

@testable import PassboltExtension
@testable import SharedUIComponents

// swift-format-ignore: AlwaysUseLowerCamelCase
final class ResourcesListExtensionCreateTests: FeaturesTestCase {

  private let completedCredential: CriticalState<AutofillExtensionContext.Credential?> = .init(.none)
  private let fetchedSecret: CriticalState<Bool> = .init(false)

  override func commonPrepare() async throws {
    try await super.commonPrepare()
    set(
      SessionScope.self,
      context: .init(
        account: .mock_ada,
        configuration: .mock_default
      )
    )
    patch(
      \AutofillExtensionContext.request,
      with: always(.list(.password))
    )
    patch(
      \AutofillExtensionContext.requestedServiceIdentifiers,
      with: always(.init())
    )
    let completedCredential: CriticalState<AutofillExtensionContext.Credential?> = self.completedCredential
    patch(
      \AutofillExtensionContext.completeWithCredential,
      with: { (credential: AutofillExtensionContext.Credential) in
        completedCredential.set(credential)
      }
    )
    patch(
      \MetadataSettingsService.typesSettings,
      with: always(.init(defaultResourceTypes: .v5, allowV4ToV5Upgrade: false))
    )
    patch(
      \ResourceEditPreparation.prepareNew,
      with: { (_: ResourceSpecification.Slug, _: ResourceFolder.ID?, _: URLString?) -> ResourceEditingContext in
        .init(editedResource: .mock_1, availableTypes: .init())
      }
    )
    patch(
      \NavigationToResourceEdit.mockPerform,
      with: { (_: Bool, context: ResourceEditViewController.Context) async throws -> Void in
        await context.success(.submittedWithResponseID)
      }
    )
    // the resource the create response ID points to
    let fetchedSecret: CriticalState<Bool> = self.fetchedSecret
    patch(
      \ResourceController.fetchSecretIfNeeded,
      with: { (_: Bool) -> JSON in
        fetchedSecret.set(true)
        return .null
      }
    )
    patch(
      \ResourceController.state,
      with: Constant(Resource.pointedByResponse).asAnyUpdatable()
    )
  }

  @MainActor func test_createResource_completesWithSubmittedCredential() async throws {
    let callbacks: ResourcesListViewController.Callbacks = .createExtensionContext(
      using: self.testedFeatures,
      allowBack: true
    )

    try await XCTUnwrap(callbacks.createResource)()

    XCTAssertEqual(self.completedCredential.get(\.self)?.password, "typed-password")
  }

  @MainActor func test_createResource_doesNotFetchSecret_ofResourceFromResponse() async throws {
    let callbacks: ResourcesListViewController.Callbacks = .createExtensionContext(
      using: self.testedFeatures,
      allowBack: false
    )

    try await XCTUnwrap(callbacks.createResource)()

    XCTAssertNotNil(self.completedCredential.get(\.self))
    XCTAssertFalse(self.fetchedSecret.get(\.self))
  }
}

extension Resource {

  /// Locally submitted resource, with the ID taken from the create response.
  fileprivate static let submittedWithResponseID: Self = {
    var resource: Resource = .mock_1
    resource.id = .mock_2
    resource.secret.password = .string("typed-password")
    return resource
  }()

  /// Other resource the user can decrypt, under the ID returned by the server.
  fileprivate static let pointedByResponse: Self = {
    var resource: Resource = .mock_2
    resource.secret.password = .string("other-password")
    return resource
  }()
}
