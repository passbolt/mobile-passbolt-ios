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

import Crypto
import Display
import Features
import NFC
import PassboltAccounts
import PassboltDatabaseOperations
import PassboltMetadata
import PassboltNetworkOperations
import PassboltResources
import PassboltSession
import PassboltSessionData
import PassboltUsers
import Shared
import SharedUIComponents

extension FeaturesRegistry {

  public mutating func usePassboltFeatures() {
    self.useOSFeatures()
    self.useNFCFeatures()
    self.useCrypto()
    self.usePassboltAccountsModule()
    self.usePassboltDatabaseOperationsModule()
    self.usePassboltNetworkOperationsModule()
    self.usePassboltResourcesModule()
    self.usePassboltSessionModule()
    self.usePassboltSessionDataModule()
    self.usePassboltUsersModule()
    self.usePassboltResourcesModule()
    self.usePassboltExtensionAccountKitImport()
    self.usePassboltMetadataModule()
    self.useLiveNavigationStateRegistry()
    self.useLiveRootNavigation()
    // it is required until navigations will become fully integrated
    self.useResourceEditNavigation()
    self.useLiveNavigationToConfirmPermissions()
    self.useLiveNavigationToConfirmAddRecipients()
    self.useLiveNavigationToConfirmUserPermissionDetails()
    self.useLiveNavigationToConfirmGroupPermissionDetails()
    self.useLiveNavigationToConfirmGroupMembers()
    self.useLiveNavigationToAutofillRoot()
    self.useLiveNavigationToNoAccounts()
    self.useLiveNavigationToAccountSelection()
    self.useLiveNavigationToAuthorization()
    self.useLiveNavigationToMFA()
    self.useLiveNavigationToUnsupportedMFA()
    self.useLiveNavigationToHomeView()
    self.useLiveNavigationToPickedCredential()
    self.useLiveNavigationToPasskeyRegistration()
    self.useLiveNavigationToPasskeyAssertion()
    self.useLiveNavigationToServerFingerprintInvalid()
    self.useLiveNavigationToResourceFolderContent()
    self.useLiveNavigationToResourcesList()
    self.useLiveNavigationToHelpMenu()
    self.useLiveNavigationToDiagnostics()

    self.useLiveNavigationToMetadataPinnedKeyValidationDialog()
    self.useLiveNavigationToExtensionSetupCompleted()
    self.useShared()
    self.useLiveNavigationToHomePresentationMenu()
  }
}
