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

internal struct ResourceDetailsView: ControlledView {

  internal let controller: ResourceDetailsViewController

  private struct IconProps {
    static let bagdeWidth: CGFloat = 32
    static let bagdeHeight: CGFloat = 32
    static let paddingExpiredIcon: CGFloat = 65
    static let padddingExpiredIconWithFavorite: CGFloat = 33
  }

  internal init(
    controller: ResourceDetailsViewController
  ) {
    self.controller = controller
  }

  internal var body: some View {
    self.contentView
      .safeAreaInset(edge: .top, spacing: 0) {
        // Same determinate refresh bar as the lists — details is a common place to sit during a refresh.
        RefreshProgressBar(
          source: self.controller.refreshSource
        )
      }
      .toolbar {
        ToolbarItemGroup(placement: .navigationBarTrailing) {
          IconButton(
            iconName: .more,
            action: { await self.controller.showMenu() }
          )
          .accessibility(identifier: "resource.details.more.button")
        }
      }
      .backgroundColor(.passboltBackground)
      .foregroundColor(.passboltPrimaryText)
      .onDisappear(perform: self.controller.coverAllFields)
      .useCustomBackButton()
      .tabbarHidden()
  }

  @MainActor @ViewBuilder private var contentView: some View {
    CommonList {
      self.headerSectionView
      with(\.containsUndefinedFields) { (containsUndefinedFields: Bool) in
        if containsUndefinedFields {
          self.undefinedContentSectionView
        }
      }
      self.fieldsSectionsView
      CommonListSpacer(minHeight: 16)
    }
    .edgesIgnoringSafeArea(.bottom)
  }

  @MainActor @ViewBuilder private var undefinedContentSectionView: some View {
    CommonListSection {
      CommonListRow {
        WarningView(message: "resource.detail.undefined.content.warning")
      }
    }
  }

  @MainActor @ViewBuilder private var headerSectionView: some View {
    CommonListSection {
      CommonListRow {
        with(\.name) { (name: String) in
          with(\.isExpired) { isExpired in
            VStack(spacing: 8) {
              with(\.favorite) { (favorite: Bool) in
                ZStack(alignment: .topTrailing) {
                  with(\.icon) { icon in
                    with(\.resourceTypeSlug) { resourceTypeSlug in

                      ResourceIconView(
                        resourceIcon: icon,
                        resourceTypeSlug: resourceTypeSlug
                      )
                      .padding(
                        top: 16,
                        leading: favorite
                          ? 16
                          : 0
                      )
                    }
                  }

                  VStack {
                    if favorite {
                      Image(named: .starFilled)
                        .foregroundColor(.passboltSecondaryOrange)
                        .frame(
                          width: IconProps.bagdeWidth,
                          height: IconProps.bagdeHeight
                        )
                        .accessibilityIdentifier("resource.detail.favorite.icon")
                    }
                    // else nothing

                    if isExpired == true {
                      Image(named: .exclamationMark)
                        .resizable()
                        .frame(
                          width: 18,
                          height: 18
                        )
                        .padding(
                          .top,
                          favorite ? IconProps.padddingExpiredIconWithFavorite : IconProps.paddingExpiredIcon
                        )
                    }
                  }
                  .alignmentGuide(.trailing) { dim in
                    dim[HorizontalAlignment.center]
                  }
                  // else nothing
                }
              }
              HStack {
                Text(name)
                  .text(
                    font: .inter(
                      ofSize: 24,
                      weight: .semibold
                    ),
                    color: .passboltPrimaryText
                  )
                  .lineLimit(1)
                if isExpired == true {
                  Text(displayable: "resource.expiry.expired")
                    .text(
                      font: .inter(
                        ofSize: 24,
                        weight: .regular
                      ),
                      color: .passboltPrimaryText
                    )
                }
                // else nothing
              }
              .multilineTextAlignment(.center)
              .frame(
                maxWidth: .infinity,
                alignment: .center
              )
            }
          }
        }
        .padding(
          leading: 16,
          bottom: 32,
          trailing: 16
        )
      }

    }
  }

  @MainActor @ViewBuilder private var fieldsSectionsView: some View {
    withEach(\.sections) { (section: ResourceDetailsSectionViewModel) in
      CommonListSection {
        Text(displayable: section.title)
          .font(.inter(ofSize: 16, weight: .bold))
          .padding(.bottom, 16)
          .accessibilityIdentifier("resource.detail.section.\(section.accessibilityIdenitifier).title")
        VStack(spacing: 0) {
          ForEach(section.fields) { (fieldModel: ResourceDetailsFieldViewModel) in
            rowView(for: fieldModel, hideTitles: section.hideFieldTitles)
          }
          ForEach(section.virtualFields) { (virtualField: ResourceDetailsSectionViewModel.VirtualField) in
            virtualFieldView(for: virtualField)
              .padding(.horizontal, 16)
          }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(Color.passboltBackgroundGray)
        .cornerRadius(4)
        // keep the container as an accessibility container, otherwise its identifier
        // is propagated onto the contained elements and shadows their own identifiers
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("resource.detail.section.\(section.accessibilityIdenitifier).content")
      }
      CommonListSpacer(minHeight: 8)
    }
    when(\.canShowMembersList) {
      with(\.permissions) { (permissions: Array<OverlappingAvatarStackView.Item>) in
        CommonListSection {
          Text(displayable: "resource.detail.section.permissions")
            .font(.inter(ofSize: 16, weight: .bold))
            .padding(.bottom, 16)
            .accessibilityIdentifier("resource.detail.section.permissions.title")
          CommonListRow(
            contentAction: self.controller.showPermissionsDetails,
            content: {
              ResourceFieldView(
                name: nil,
                content: {
                  OverlappingAvatarStackView(permissions)
                    .frame(height: 40)
                }
              )
              .accessibilityIdentifier("resource.detail.section.permissions.content")
            },
            accessory: DisclosureIndicatorImage.init
          )
        }
        CommonListSpacer(minHeight: 8)
      }
    }
  }

  private func createAction(
    for action: ResourceDetailsFieldViewModel.Action,
    path: ResourceType.FieldPath
  ) -> @Sendable () async throws -> Void {
    switch action {
    case .copy:
      return { () async throws -> Void in
        await self.controller.copyFieldValue(path: path)
      }

    case .reveal:
      return { () async throws -> Void in
        await self.controller.revealFieldValue(path: path)
      }

    case .hide:
      return { @MainActor () async throws -> Void in
        self.controller.coverFieldValue(path: path)
      }
    }
  }

  @MainActor @ViewBuilder private func rowView(
    for fieldModel: ResourceDetailsFieldViewModel,
    hideTitles: Bool
  ) -> some View {
    CommonListRow(
      contentAction: fieldModel.mainAction.map { createAction(for: $0, path: fieldModel.path) },
      content: {
        self.fieldView(for: fieldModel, hideTitles: hideTitles)
          .padding(.leading, 16)
      },
      accessoryAction: fieldModel.accessoryAction.map { createAction(for: $0, path: fieldModel.path) },
      accessory: {
        Group {
          switch fieldModel.accessoryAction {
          case .copy:
            CopyButtonImage()
              .accessibilityAddTraits(.isButton)
              .accessibilityIdentifier("copy.button.\(fieldModel.name.string())")

          case .reveal:
            RevealButtonImage()
              .accessibilityAddTraits(.isButton)
              .accessibilityIdentifier("reveal.button.\(fieldModel.name.string())")

          case .hide:
            CoverButtonImage()
              .accessibilityAddTraits(.isButton)
              .accessibilityIdentifier("hide.button.\(fieldModel.name.string())")

          case .none:
            EmptyView()
          }
        }
        .padding(.trailing, 16)
      }
    )
  }

  @MainActor @ViewBuilder private func virtualFieldView(
    for virtualField: ResourceDetailsSectionViewModel.VirtualField
  ) -> some View {
    switch virtualField {
    case .location(let location):
      CommonListRow(
        contentAction: { await self.controller.showLocationDetails() },
        content: {
          ResourceFieldView(
            name: "resource.detail.section.location",
            content: {
              FolderLocationView(locationElements: location)
            }
          )
        },
        accessory: { DisclosureIndicatorImage() }
      )

    case .tags(let tags):
      CommonListRow(
        contentAction: { await self.controller.showTagsDetails() },
        content: {
          ResourceFieldView(
            name: "resource.detail.section.tags",
            content: {
              CompactTagsView(tags: tags)
            }
          )
        },
        accessory: { DisclosureIndicatorImage() }
      )
      .accessibilityIdentifier("resource.detail.tags.row")
    case .expiration(let isExpired, let expiryFormat):
      CommonListRow(
        content: {
          ResourceFieldView(
            name: "resource.detail.section.expiry",
            content: {
              ResourceRelativeDateView(viewModel: expiryFormat.viewModel(isExpired: isExpired))
            }
          )
        }
      )
    case .additionalURIs(let uris):
      CommonListRow(
        content: {
          ResourceFieldView(
            name: "resource.detail.section.additionalURIs",
            content: {
              Text(uris.map { "\u{2022} \($0)" }.joined(separator: "\n"))
                .text(
                  .leading,
                  lines: .none,
                  font: .inter(
                    ofSize: 14,
                    weight: .regular
                  ),
                  color: .passboltSecondaryText
                )
            }
          )
        }
      )
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  @MainActor @ViewBuilder private func fieldView(
    for fieldModel: ResourceDetailsFieldViewModel,
    hideTitles: Bool
  ) -> some View {
    ResourceFieldView(
      name: hideTitles ? nil : fieldModel.name,
      content: {
        switch fieldModel.value {
        case .plain(let value):
          Text(value)
            .text(
              .leading,
              lines: .none,
              font: .inter(
                ofSize: 14,
                weight: .regular
              ),
              color: .passboltSecondaryText
            )
            .accessibilityIdentifier("text.value.\(fieldModel.name.string())")

        case .selectable(let value):
          Text(value)
            .text(
              .leading,
              lines: .none,
              font: .inter(
                ofSize: 14,
                weight: .regular
              ),
              color: .passboltSecondaryText
            )
            .textSelection(.enabled)
            .accessibilityIdentifier("text.value.\(fieldModel.name.string())")

        case .encrypted:
          Text("••••••••")
            .text(
              .leading,
              lines: 1,
              font: .inter(
                ofSize: 14,
                weight: .regular
              ),
              color: .passboltSecondaryText
            )
            .accessibilityIdentifier("text.encrypted.\(fieldModel.name.string())")

        case .longEncrypted:
          Text(
            verbatim:
              "Never gonna give you up. Never gonna let you down. Never gonna run around and desert you. "
              + "Never gonna make you cry. Never gonna say goodbye. Never gonna tell a lie and hurt you."
          )
          .obfuscated(ofSize: 14)
          .lineLimit(.none)
          .foregroundStyle(Color.passboltSecondaryText)
          .accessibilityIdentifier("text.encrypted.\(fieldModel.name.string())")

        case .password(let value):
          // password has specific font to be displayed
          ColoredPasswordView(password: value, defaultColor: .passboltSecondaryText)
            .text(
              .leading,
              lines: .none,
              font: .inconsolata(
                ofSize: 14,
                weight: .regular
              ),
              color: .none
            )
            .accessibilityIdentifier("text.password.\(fieldModel.name.string())")

        case .encryptedTOTP:
          TOTPValueView(value: .none)

        case .totp(hash: _, let generateTOTP):
          AutoupdatingTOTPValueView(generateTOTP: generateTOTP)

        case .placeholder(let value):
          Text(value)
            .text(
              .leading,
              lines: .none,
              font: .interItalic(
                ofSize: 12,
                weight: .regular
              ),
              color: .passboltSecondaryText
            )

        case .invalid(let error):
          Text(displayable: error.displayableMessage)
            .text(
              .leading,
              lines: .none,
              font: .interItalic(
                ofSize: 14,
                weight: .regular
              ),
              color: .passboltSecondaryRed
            )
        }
      }
    )
  }

}

extension RelativeDateDisplayableFormat {
  fileprivate func viewModel(isExpired: Bool) -> ResourceRelativeDateViewModel {
    ResourceRelativeDateViewModel(
      relativeDate: localizedRelativeString,
      intervalNumber: number,
      pastDatePrefix: "resource.detail.section.expiry.expired",
      futureDatePrefix: "resource.detail.section.expiry.willExpire",
      isPastDate: isExpired
    )
  }
}

private struct ColoredPasswordView: View {
  typealias AttributedString = Foundation.AttributedString
  private let password: String
  private let defaultColor: Color
  private let rules: [String: Color] = [
    "\\P{L}": .passboltSecondaryRed,
    "\\p{N}": .passboltPrimaryBlue,
  ]

  fileprivate init(
    password: String,
    defaultColor: Color = .passboltSecondaryText
  ) {
    self.password = password
    self.defaultColor = defaultColor
  }

  var body: some View {
    Text(self.coloredPassword)
      .text(
        .leading,
        lines: .none,
        font: .inconsolata(
          ofSize: 14,
          weight: .regular
        ),
        color: .none
      )
      .fixedSize(horizontal: false, vertical: true)
  }

  private var coloredPassword: AttributedString {
    var attributed: AttributedString = .init(self.password)
    let entireString: Range = attributed.startIndex ..< attributed.endIndex
    attributed[entireString].foregroundColor = self.defaultColor

    for (regex, color) in self.rules {
      guard let pattern = try? NSRegularExpression(pattern: regex, options: [.useUnicodeWordBoundaries]) else {
        continue
      }
      let range: NSRange = NSRange(self.password.startIndex..., in: self.password)
      let matches = pattern.matches(in: self.password, options: [], range: range)
      for match in matches {
        if let range = Range(match.range, in: attributed) {
          attributed[range].foregroundColor = color
        }
      }
    }

    return attributed
  }
}

#if DEBUG
internal struct ResourceDetailsView_Previews: PreviewProvider {

  internal static var previews: some View {
    createPreview(
      ResourceDetailsView.self,
      with: Resource.ID()
    )
    .wrapInNavigationStack()
  }

  internal static func makeSnapshotPreview() async -> some View {
    await createSnapshotPreview(
      ResourceDetailsView.self,
      with: Resource.ID()
    )
    .wrapInNavigationStack()
  }

  internal static func makePasskeySnapshotPreview() async -> some View {
    await createSnapshotPreview(
      ResourceDetailsView.self,
      with: Resource.ID(),
      using: ResourceDetailsViewController.passkeyPreviewDependencies
    )
    .wrapInNavigationStack()
  }
}
#endif
