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

@MainActor
final internal class GroupsExplorerTests: UITestCase {

  func test_asALoggedInUserICanOpenTheGroupsExplorer() async throws {
    await executeSteps {
      SelectFilter(.groups)
      On(GroupsExplorerScreen.self, timeout: .networkCall) { groups in
        WaitForRefreshToComplete(groups.list)
        Verify(groups.filterButton.isHittable, "Filter button is available")
        Verify(groups.createButton.exists == false, "Groups are not created from the application")
        Verify(groups.backButton.exists == false, "The group list is the root of the mode")
      }
    }
  }

  func test_asALoggedInUserICanOpenAGroupAndGoBackToTheGroupList() async throws {
    let group: UserGroupTestData = .bettyGroup

    await executeSteps {
      OpenGroupContent(groupName: group.groupName)
      On(HomeListScreen.self) { home in
        Verify(home.backButton.isHittable, "Back button is offered inside a group")
        Tap(home.backButton, "Leave the group")
      }
      On(GroupsExplorerScreen.self, timeout: .networkCall) { groups in
        WaitFor(groups.title, "Back on the group list")
      }
    }
  }

  func test_asALoggedInUserISeeAResourceSharedWithAGroupUnderThatGroup() async throws {
    let group: UserGroupTestData = .bettyGroup
    let resourceName: ResourceName = "GroupsFilterTestiOS".withDateSuffix().withRandomSuffix()

    await executeSteps {
      Group("Create a dedicated resource") {
        SelectFilter(.allItems)
        CreateResource(resourceName: resourceName)
        VerifySnackBarMessage(expectedMessage: "New password has been created")
      }

      Group("Share it with the group") {
        OpenResourceDetails(resourceName: resourceName)
        On(ResourceDetailsScreen.self) { details in
          ScrollUntilVisible(details.permissionsContent, "Permissions section")
          Tap(details.permissionsContent, "Open permissions")
        }
        On(PermissionsListScreen.self) { permissions in
          Tap(permissions.editButton, "Edit permissions")
        }
        On(ConfirmPermissionsScreen.self, timeout: .longNetworkCall) { confirm in
          AddPermissionForGroup(groupName: group.groupName)
          Tap(confirm.confirmButton, "Confirm the recipients")
        }
        On(PermissionsListScreen.self, timeout: .longNetworkCall) { permissions in
          WaitFor(
            permissions.collectionView.staticTexts[group.groupName],
            timeout: .longNetworkCall,
            "The group holds the permission"
          )
          Tap(permissions.backButton, "Back to the resource details")
        }
        On(ResourceDetailsScreen.self) { details in
          Tap(details.backButton, "Back to the home list")
        }
      }

      Group("The resource is listed under the group") {
        OpenGroupContent(groupName: group.groupName)
        On(HomeListScreen.self) { home in
          // The group holds more than one page of resources, so the dedicated one is looked up by search
          // instead of by scrolling the list.
          TypeText(resourceName, into: home.searchField, "Search within the group")
          WaitFor(
            home.resourceCell(named: resourceName),
            timeout: .longNetworkCall,
            "The shared resource is listed under the group"
          )
        }
        ClearSearchField()
      }

      Group("Delete the dedicated resource") {
        SelectFilter(.allItems)
        DeleteResource(resourceName: resourceName)
      }
    }
  }

  func test_asALoggedInUserICanSearchForAGroupByName() async throws {
    let group: UserGroupTestData = .bettyGroup
    let unmatchableQuery: String = "NoSuchGroup".withRandomSuffix()

    await executeSteps {
      SelectFilter(.groups)
      On(GroupsExplorerScreen.self, timeout: .networkCall) { groups in
        WaitForRefreshToComplete(groups.list)
        TypeText(group.groupName, into: groups.searchField, "Search for the group")
        WaitFor(
          groups.groupRow(named: group.groupName),
          timeout: .networkCall,
          "Matching group is listed"
        )
        TypeText(unmatchableQuery, into: groups.searchField, "Search for a name no group has")
        WaitFor(groups.emptyListMessage, timeout: .networkCall, "Empty results placeholder is displayed")
      }
      ClearSearchField()
    }
  }

  func test_asALoggedInUserICanSearchWithinAGroup() async throws {
    let group: UserGroupTestData = .bettyGroup
    let unmatchableQuery: String = "NoSuchResource".withRandomSuffix()

    await executeSteps {
      OpenGroupContent(groupName: group.groupName)
      On(HomeListScreen.self) { home in
        TypeText(unmatchableQuery, into: home.searchField, "Search for a name no resource has")
        WaitFor(home.emptyListMessage, timeout: .networkCall, "Empty results placeholder is displayed")
        Verify(home.navigationBar(titled: group.groupName).exists, "Still inside the group")
      }
      ClearSearchField()
    }
  }

  func test_asALoggedInUserICanOpenAResourceFromAGroup() async throws {
    let group: UserGroupTestData = .bettyGroup

    await executeSteps {
      OpenGroupContent(groupName: group.groupName)
      On(HomeListScreen.self) { home in
        WaitFor(home.firstResourceCell, timeout: .networkCall, "The group holds resources")
        Tap(home.firstResourceCell, "Open the first resource")
      }
      On(ResourceDetailsScreen.self, timeout: .networkCall) { details in
        Tap(details.backButton, "Back from the resource details")
      }
      On(HomeListScreen.self) { home in
        WaitFor(
          home.navigationBar(titled: group.groupName),
          timeout: .networkCall,
          "Back inside the group rather than on the group list"
        )
      }
    }
  }

  func test_asALoggedInUserICanOpenTheResourceContextualMenuFromAGroup() async throws {
    let group: UserGroupTestData = .bettyGroup

    await executeSteps {
      OpenGroupContent(groupName: group.groupName)
      On(HomeListScreen.self) { home in
        WaitFor(home.firstResourceCellMenuButton, timeout: .networkCall, "Menu button of the first row")
        Tap(home.firstResourceCellMenuButton, "Open the contextual menu")
      }
      On(ResourceContextMenuScreen.self, timeout: .networkCall) { menu in
        Verify(menu.copyPasswordButton.exists, "The menu offers the resource actions")
        Tap(menu.closeButton, "Close the menu")
      }
    }
  }

  func test_asALoggedInUserReturnsToTheGroupListAfterSwitchingModes() async throws {
    let group: UserGroupTestData = .bettyGroup

    await executeSteps {
      OpenGroupContent(groupName: group.groupName)
      SelectFilter(.allItems)
      On(HomeListScreen.self) { home in
        WaitFor(home.navigationBar(of: .allItems), timeout: .networkCall, "All items list is displayed")
      }
      SelectFilter(.groups)
      On(GroupsExplorerScreen.self, timeout: .networkCall) { groups in
        WaitFor(groups.title, "The explorer reopens on the group list")
        Verify(groups.backButton.exists == false, "Not inside a group")
      }
    }
  }

  func test_asALoggedInUserCanScrollThroughAGroupHoldingMoreThanOnePageOfResources() async throws {
    let group: UserGroupTestData = .bettyGroup

    await executeSteps {
      OpenGroupContent(groupName: group.groupName)
      On(HomeListScreen.self) { home in
        WaitFor(home.firstResourceCell, timeout: .networkCall, "The group holds resources")
        VerifyListScrollsPastItsFirstWindow(
          firstCell: home.firstResourceCell,
          emptyListMessage: home.emptyListMessage
        )
      }
    }
  }
}

// MARK: - Helper Steps

private struct VerifyListScrollsPastItsFirstWindow: UITestStep {

  internal var name: String { "Verify the list scrolls past its first window" }

  private let firstCell: XCUIElement
  private let emptyListMessage: XCUIElement
  private let maxSwipeCount: Int
  private let file: StaticString
  private let line: UInt

  fileprivate init(
    firstCell: XCUIElement,
    emptyListMessage: XCUIElement,
    maxSwipeCount: Int = 12,
    file: StaticString = #fileID,
    line: UInt = #line
  ) {
    self.firstCell = firstCell
    self.emptyListMessage = emptyListMessage
    self.maxSwipeCount = maxSwipeCount
    self.file = file
    self.line = line
  }

  @MainActor internal func execute() throws {
    let initialIdentifier: String = self.firstCell.identifier
    guard initialIdentifier.isEmpty == false
    else { throw AssertionFailure("No resource row is rendered to scroll from", file: self.file, line: self.line) }

    let start: XCUICoordinate = self.application.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
    let end: XCUICoordinate = self.application.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
    var swipeCount: Int = 0
    while swipeCount < self.maxSwipeCount && self.firstCell.identifier == initialIdentifier {
      start.press(forDuration: 0.05, thenDragTo: end)
      swipeCount += 1
    }

    if self.firstCell.identifier == initialIdentifier {
      throw AssertionFailure(
        "The rendered window did not move after \(self.maxSwipeCount) scroll gestures",
        file: self.file,
        line: self.line
      )
    }
    if self.emptyListMessage.exists {
      throw AssertionFailure(
        "The list ended up empty while scrolling through the group",
        file: self.file,
        line: self.line
      )
    }
  }
}
