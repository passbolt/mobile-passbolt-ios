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
final internal class TagsExplorerTests: UITestCase {

  func test_asALoggedInUserICanOpenTheTagsExplorer() async throws {
    await executeSteps {
      SelectFilter(.tags)
      On(TagsExplorerScreen.self, timeout: .networkCall) { tags in
        WaitForRefreshToComplete(tags.list)
        Verify(tags.createButton.exists == false, "Tags are not created from the application")
        Verify(tags.backButton.exists == false, "The tag list is the root of the mode")
      }
    }
  }

  func test_asALoggedInUserICanOpenATagAndGoBackToTheTagList() async throws {
    let tag: TagTestData = .automate

    await executeSteps {
      OpenTagContent(slug: tag.slug)
      On(HomeListScreen.self) { home in
        Verify(home.backButton.isHittable, "Back button is offered inside a tag")
        Tap(home.backButton, "Leave the tag")
      }
      On(TagsExplorerScreen.self, timeout: .networkCall) { tags in
        WaitFor(tags.title, "Back on the tag list")
      }
    }
  }

  func test_asALoggedInUserISeeTheResourcesCarryingATagUnderThatTag() async throws {
    let tag: TagTestData = .automate

    await executeSteps {
      OpenTagContent(slug: tag.slug)
      On(HomeListScreen.self) { home in
        WaitFor(home.firstResourceCell, timeout: .longNetworkCall, "The tag holds resources")
        Verify(home.emptyListMessage.exists == false, "No empty results placeholder is displayed")
      }
    }
  }

  func test_asALoggedInUserICanSearchForATagBySlug() async throws {
    let tag: TagTestData = .automate
    let unmatchableQuery: String = "NoSuchTag".withRandomSuffix()

    await executeSteps {
      SelectFilter(.tags)
      On(TagsExplorerScreen.self, timeout: .networkCall) { tags in
        WaitForRefreshToComplete(tags.list)
        TypeText(tag.slug, into: tags.searchField, "Search for the tag")
        WaitFor(tags.tagRow(slug: tag.slug), timeout: .networkCall, "Matching tag is listed")
        TypeText(unmatchableQuery, into: tags.searchField, "Search for a slug no tag has")
        WaitFor(tags.emptyListMessage, timeout: .networkCall, "Empty results placeholder is displayed")
      }
      ClearSearchField()
    }
  }

  func test_asALoggedInUserICanSearchWithinATag() async throws {
    let tag: TagTestData = .automate
    let unmatchableQuery: String = "NoSuchResource".withRandomSuffix()

    await executeSteps {
      OpenTagContent(slug: tag.slug)
      On(HomeListScreen.self) { home in
        TypeText(unmatchableQuery, into: home.searchField, "Search for a name no resource has")
        WaitFor(home.emptyListMessage, timeout: .networkCall, "Empty results placeholder is displayed")
        Verify(home.navigationBar(titled: tag.slug).exists, "Still inside the tag")
      }
      ClearSearchField()
    }
  }

  func test_asALoggedInUserICanOpenAResourceFromATag() async throws {
    let tag: TagTestData = .automate

    await executeSteps {
      OpenTagContent(slug: tag.slug)
      On(HomeListScreen.self) { home in
        WaitFor(home.firstResourceCell, timeout: .networkCall, "The tag holds resources")
        Tap(home.firstResourceCell, "Open the first resource")
      }
      On(ResourceDetailsScreen.self, timeout: .networkCall) { details in
        Tap(details.backButton, "Back from the resource details")
      }
      On(HomeListScreen.self) { home in
        WaitFor(
          home.navigationBar(titled: tag.slug),
          timeout: .networkCall,
          "Back inside the tag rather than on the tag list"
        )
      }
    }
  }

  func test_asALoggedInUserICanFindResourcesByTagFromTheAllItemsList() async throws {
    let tag: TagTestData = .automate

    await executeSteps {
      SelectFilter(.allItems)
      On(HomeListScreen.self) { home in
        WaitForRefreshToComplete(home.list)
        TypeText(tag.slug, into: home.searchField, "Search by tag")
        WaitFor(home.firstResourceCell, timeout: .longNetworkCall, "Tagged resources are listed")
        Verify(home.emptyListMessage.exists == false, "No empty results placeholder is displayed")
      }
      ClearSearchField()
    }
  }

  func test_asALoggedInUserISeeTheTagsOfAResourceOnItsDetails() async throws {
    let tag: TagTestData = .automate

    await executeSteps {
      OpenTagContent(slug: tag.slug)
      On(HomeListScreen.self) { home in
        WaitFor(home.firstResourceCell, timeout: .networkCall, "The tag holds resources")
        Tap(home.firstResourceCell, "Open the first resource")
      }
      On(ResourceDetailsScreen.self, timeout: .networkCall) { details in
        ScrollUntilVisible(details.tagsRow, "Scroll to the tags row")
        Tap(details.tagsRow, "Open the tags details")
      }
      On(ResourceTagsDetailsScreen.self, timeout: .networkCall) { tags in
        WaitFor(
          tags.tagItem(slug: tag.slug),
          timeout: .networkCall,
          "The resource carries the tag it was opened from"
        )
        Tap(tags.backButton, "Back to the resource details")
      }
    }
  }
}
