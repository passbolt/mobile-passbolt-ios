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

internal struct OpenTagContent: CombinedUITestStep {

  internal let name: String
  private let slug: String

  internal init(slug: String) {
    self.name = "OpenTagContent: \(slug)"
    self.slug = slug
  }

  @UITestStepsBuilder
  @MainActor
  internal var steps: Array<UITestStep> {
    SelectFilter(.tags)
    On(TagsExplorerScreen.self, timeout: .networkCall) { tags in
      WaitForRefreshToComplete(tags.list)
      WaitFor(
        tags.tagRow(slug: self.slug),
        timeout: .networkCall,
        "\(self.slug) is listed"
      )
      When(tags.tagRow(slug: self.slug).isHittable == false, "Tag is below the fold") {
        ScrollUntilVisible(tags.tagRow(slug: self.slug), "Scroll to \(self.slug)")
      }
      Tap(tags.tagRow(slug: self.slug), "Open \(self.slug)")
    }
    On(HomeListScreen.self, timeout: .networkCall) { home in
      WaitFor(
        home.navigationBar(titled: self.slug),
        timeout: .networkCall,
        "Tag content is displayed"
      )
      WaitForRefreshToComplete(home.list)
    }
  }
}
