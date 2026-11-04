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

import Display
import FeatureScopes
import Metadata
import OSFeatures
import Resources
import Session
import SessionData
import SharedUIComponents
import Users

internal final class ResourceFolderContentViewController: ViewController {

  internal nonisolated let viewState: ViewStateSource<ViewState>
  // swift-format-ignore: NeverUseImplicitlyUnwrappedOptionals
  internal var searchController: ResourceSearchDisplayController!  // lazy?
  // swift-format-ignore: NeverUseImplicitlyUnwrappedOptionals
  internal var contentController: ResourceFolderContentDisplayController!  // lazy?

  private let autofillContext: AutofillExtensionContext
  private let resourceFolders: ResourceFolders
  private let navigationToHomePresentationMenu: NavigationToHomePresentationMenu

  private let requestedServiceIdentifiers: Array<AutofillExtensionContext.ServiceIdentifier>
  private let context: Context
  private let features: Features

  internal init(
    context: Context,
    features: Features
  ) throws {
    self.context = context
    self.features = features

    self.autofillContext = features.instance()
    self.resourceFolders = try features.instance()
    self.navigationToHomePresentationMenu = try features.instance()

    let session: Session = try features.instance()
    let requestedServiceIdentifiers: Array<AutofillExtensionContext.ServiceIdentifier> = self.autofillContext
      .requestedServiceIdentifiers()
    self.requestedServiceIdentifiers = requestedServiceIdentifiers
    let oneTimeCodeMode: Bool = self.autofillContext.requestedCredentialKind() == .oneTimeCode
    let passkeyAssertion: PasskeyAssertionParameters? = self.autofillContext.listedPasskeyAssertion()

    let folderName: DisplayableString =
      context.folderDetails.map { .raw($0.name) }
      ?? .localized("home.presentation.mode.folders.explorer.title")

    let viewState: ViewStateSource<ViewState> = .init(
      initial: .init(
        folderName: folderName,
        folderShared: context.folderDetails?.shared ?? false,
        isRoot: context.folderDetails == .none
      )
    )
    self.viewState = viewState

    self.searchController = try features.instance(
      context: .init(
        searchPrompt: context.searchPrompt,
        onPresentationMenuTap: {
          try await self.navigationToHomePresentationMenu.perform()
        },
        onAvatarTap: {
          await session.close(.none)
        }
      )
    )

    self.contentController = try features.instance(
      context: .init(
        folderName: folderName,
        filter: ComputedVariable(
          transformed: searchController
            .searchText,
          { update -> ResourceFoldersFilter in
            let text: String = try update.value
            return ResourceFoldersFilter(
              sorting: .nameAlphabetically,
              text: text,
              folderID: context.folderDetails?.id,
              flattenContent: !text.isEmpty,
              permissions: [],
              otpOnly: oneTimeCodeMode,
              passkeyAssertion: passkeyAssertion
            )
          }
        )
        .asAnyUpdatable(),
        // every listed passkey can sign, suggesting them would repeat the whole list
        suggestionFilter: { (resource: ResourceListItemDSV) -> Bool in
          passkeyAssertion == .none && requestedServiceIdentifiers.matches(resource)
        },
        createFolder: .none,
        // passkeys are created only by relying parties, resources only in root or owned / write folders
        createResource: passkeyAssertion == .none && context.folderDetails?.permission != .read
          ? self.createResource
          : .none,
        selectFolder: { [weak self] in try await self?.selectFolder($0) },
        selectResource: { [weak self] in try await self?.selectResource($0) },
        openResourceMenu: .none,
        showsOneTimeCodes: oneTimeCodeMode
      )
    )
  }
}

extension ResourceFolderContentViewController {

  internal struct Context {

    // none means root
    internal var folderDetails: ResourceFolder?
    internal var searchPrompt: DisplayableString = .localized(key: "resources.search.placeholder")
  }

  internal struct ViewState: Equatable {

    internal var folderName: DisplayableString
    internal var folderShared: Bool
    internal var isRoot: Bool
  }
}

extension ResourceFolderContentViewController {

  internal final func createResource() async throws {
    let resourceEditPreparation: ResourceEditPreparation = try self.features.instance()
    let metadataSettingsService: MetadataSettingsService = try self.features.instance()
    let typesSettings: MetadataTypesSettings = metadataSettingsService.typesSettings()
    let resourceTypeSlug: ResourceSpecification.Slug =
      self.autofillContext.requestedCredentialKind() == .oneTimeCode
      ? typesSettings.defaultTOTPResourceTypeSlug
      : typesSettings.defaultResourceTypeSlug

    let editingContext: ResourceEditingContext = try await resourceEditPreparation.prepareNew(
      resourceTypeSlug,
      self.context.folderDetails?.id,
      requestedServiceIdentifiers.first.map { URLString(rawValue: $0.rawValue) }
    )
    let navigationToCreateResource: NavigationToResourceEdit = try self.features.instance()
    try await navigationToCreateResource.perform(
      context: .init(
        editingContext: editingContext,
        success: { [autofillContext, features] resource in
          await consumingErrors {
            try await autofillContext.complete(with: resource, using: features)
          }
        }
      )
    )
  }

  @Sendable internal func selectResource(
    _ resourceID: Resource.ID
  ) async throws {
    guard self.autofillContext.listedPasskeyAssertion() == .none
    else {
      // the secret is fetched to sign, never filled
      return try await self.autofillContext.completePasskeyAssertion(with: resourceID, using: self.features)
    }
    let features: Features = try self.features.branch(
      scope: ResourceScope.self,
      context: resourceID
    )
    let resourceController: ResourceController = try features.instance()
    try await resourceController.fetchSecretIfNeeded(force: true)
    let resource: Resource = try await resourceController.state.value

    try self.autofillContext.complete(with: resource, using: features)
  }

  internal final func selectFolder(
    _ resourceFolderID: ResourceFolder.ID
  ) async throws {
    let folderDetails: ResourceFolder = try await self.resourceFolders.details(resourceFolderID)

    let navigationToResourceFolderContents: NavigationToResourceFolderContents = try self.features.instance()
    try await navigationToResourceFolderContents.perform(
      context: .init(
        folderDetails: folderDetails
      )
    )
  }

  internal func closeExtension() {
    self.autofillContext.cancelAndCloseExtension()
  }
}
