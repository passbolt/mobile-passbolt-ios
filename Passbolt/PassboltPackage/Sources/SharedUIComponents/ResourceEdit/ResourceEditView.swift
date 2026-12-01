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

public struct ResourceEditView: ControlledView {

  public let controller: ResourceEditViewController
  @FocusState private var focusState

  public init(
    controller: ResourceEditViewController
  ) {
    self.controller = controller
  }

  public var body: some View {
    withAlert(\.alert) {
      self.with(\.isPreparingForm) { (isPreparingForm: Bool) in
        if isPreparingForm {
          LoaderView()
        }
        else {
          self.contentView
        }
      }
      .backgroundColor(.passboltBackground)
    }
    .navigationBarBackButtonHidden()
    .toolbar {  // replace back button
      ToolbarItemGroup(placement: .navigationBarLeading) {
        BackButton(action: self.controller.navigateBack)
      }
    }
    .navigationTitle(
      displayable: self.controller.editsExisting
        ? "resource.edit.title"
        : "resource.edit.create.title"
    )
    .navigationBarTitleDisplayMode(.inline)
    .backgroundColor(.passboltBackground)
    .foregroundColor(.passboltPrimaryText)
    .accessibilityIdentifier("screen.resource.edit")
    .tabbarHidden()
  }

  @MainActor @ViewBuilder private var contentView: some View {
    CommonList {
      CommonListSection {
        VStack(spacing: 8) {
          VStack(alignment: .leading, spacing: 0) {
            WithViewState(
              from: self.controller,
              at: \.containsUndefinedFields
            ) { (containsUndefinedFields: Bool) in
              if containsUndefinedFields {
                self.undefinedContentSectionView
              }
            }

            with(\.nameField) { nameField in
              if let nameField {
                self.fieldView(for: nameField)
              }
            }

            when(\.showsV4UpgradeBanner) {
              V4UpgradeBannerView(
                upgradeAction: { @MainActor in
                  await self.controller.upgradeResourceToV5()
                },
                learnMoreAction: { @MainActor in
                  await self.controller.openV4UpgradeLearnMore()
                }
              )
              .padding(.vertical, 12)
            }

            whenFalse(\.mainForm.fields.isEmpty) {
              with(\.mainForm) { mainForm in
                Text(displayable: mainForm.title)
                  .font(.inter(ofSize: 16, weight: .bold))
                  .padding(.vertical, 20)
                VStack(spacing: 16) {
                  withEach(\.mainForm.fields) { field in
                    self.fieldView(for: field)
                  }
                  when(\.isStandaloneTOTP) {
                    LinkButton(
                      title: "otp.edit.form.advanced.button.title",
                      iconName: .cog,
                      action: self.controller.navigateToOTPAdvancedSettings
                    )
                    .padding(.vertical, 8)
                  }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .backgroundColor(.passboltBackgroundGray)
                .cornerRadius(4)
              }
            }
          }
          whenFalse(\.showsAdvancedSettings) {
            SecondaryButton(
              title: "resource.create.advanced.button",
              action: { @MainActor in
                self.controller.showAdvancedSettings()
              }
            )
            .padding(.bottom, 96)
          }

          CommonListSpacer(minHeight: 16)

        }
        .padding(.top, 16)
      }
      .backgroundColor(.passboltBackground)
      when(\.showsAdvancedSettings) {
        when(\.canAddAdditionalSecrets) {
          CommonListSection {
            VStack(alignment: .leading, spacing: 16) {
              Text(displayable: "resource.create.additional.secrets.title")
                .font(.inter(ofSize: 16, weight: .bold))
                .padding(.vertical, 20)
              VStack(spacing: 16) {
                withEach(\.mainForm.additionalOptions) { (additionalOption: MainFormViewModel.AdditionalOption) in
                  self.additionalActionView(for: additionalOption)
                }
              }
              .padding(.horizontal, 16)
              .padding(.vertical, 8)
              .backgroundColor(.passboltBackgroundGray)
              .cornerRadius(4)
            }
          }
          .backgroundColor(.passboltBackground)
        }
        with(\.mainForm.metadataOptions) { metadataOptions in
          if metadataOptions.isEmpty == false {
            CommonListSection {
              VStack(alignment: .leading, spacing: 16) {
                Text(displayable: "resource.edit.section.metadata.title")
                  .font(.inter(ofSize: 16, weight: .bold))
                  .padding(.vertical, 20)
                VStack(spacing: 16) {
                  withEach(\.mainForm.metadataOptions) { (additionalOption: MainFormViewModel.MetadataOption) in
                    self.additionalActionView(for: additionalOption)
                  }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .backgroundColor(.passboltBackgroundGray)
                .cornerRadius(4)
              }
            }
            .backgroundColor(.passboltBackground)
          }
        }
        CommonListSection {
          Rectangle()
            .frame(height: 120)
            .foregroundStyle(Color.clear)
        }
        .backgroundColor(.passboltBackground)
      }
    }
    .backgroundColor(.passboltBackground)
    .overlay(alignment: .bottom) {
      VStack {
        Spacer()
        VStack(spacing: 0) {
          self.actionButtonView
            .padding(.vertical, 16)
        }
        .backgroundColor(.passboltBackground)
      }
      .ignoresSafeArea(.keyboard)
    }
  }

  @MainActor @ViewBuilder private func additionalActionView(
    for additionalOption: MainFormViewModel.AdditionalOption
  ) -> some View {
    CommonListRow(
      contentAction: self.action(for: additionalOption),
      content: {
        ResourceFieldView(
          name: nil,
          content: {
            HStack(spacing: 16) {
              Image(named: additionalOption.iconName)
                .renderingMode(.template)
                .foregroundStyle(Color.passboltPrimaryText)
              Text(displayable: additionalOption.title)
                .font(.inter(ofSize: 14, weight: .semibold))
                .foregroundColor(.passboltPrimaryText)
            }
          }
        )
      },
      accessory: DisclosureIndicatorImage.init
    )
  }

  @MainActor @ViewBuilder private func additionalActionView(
    for metadataOption: MainFormViewModel.MetadataOption
  ) -> some View {
    switch metadataOption {
    case .editDescription:
      CommonListRow(
        contentAction: self.controller.editMetadataDescription,
        content: {
          ResourceFieldView(
            name: nil,
            content: {
              HStack(spacing: 16) {
                Image(named: .description)
                Text(displayable: metadataOption.title)
                  .font(.inter(ofSize: 14, weight: .semibold))
                  .foregroundColor(.passboltPrimaryText)
              }
            }
          )
        },
        accessory: DisclosureIndicatorImage.init
      )
    case .addtionalURIs:
      CommonListRow(
        contentAction: self.controller.editAdditionalURIs,
        content: {
          ResourceFieldView(
            name: nil,
            content: {
              HStack(spacing: 16) {
                Image(named: .link)
                Text(displayable: metadataOption.title)
                  .font(.inter(ofSize: 14, weight: .semibold))
                  .foregroundColor(.passboltPrimaryText)
              }
            }
          )
        },
        accessory: DisclosureIndicatorImage.init
      )
    case .editIcon:
      CommonListRow(
        contentAction: self.controller.editIcon,
        content: {
          ResourceFieldView(
            name: nil,
            content: {
              HStack(spacing: 16) {
                Image(named: .paintbrush)
                Text(displayable: metadataOption.title)
                  .font(.inter(ofSize: 14, weight: .semibold))
                  .foregroundColor(.passboltPrimaryText)
              }
            }
          )
        },
        accessory: DisclosureIndicatorImage.init
      )
    }
  }

  @MainActor @ViewBuilder private var undefinedContentSectionView: some View {
    CommonListSection {
      CommonListRow {
        WarningView(message: "resource.form.undefined.content.warning")
      }
    }
  }

  @MainActor private func action(for option: MainFormViewModel.AdditionalOption) -> @Sendable () async -> Void {
    switch option {
    case .addNote:
      return self.controller.editNote
    case .addPassword:
      return self.controller.addPassword
    case .addTOTP:
      return self.controller.createOrEditTOTP
    case .addCustomFields:
      return self.controller.editCustomFields
    }
  }

  /// Prepare the view for a specific field view model.
  @MainActor @ViewBuilder private func fieldView(for fieldModel: ResourceEditFieldViewModel) -> some View {
    switch fieldModel.value {
    case .plainShort(let state):
      FormTextFieldView(
        title: fieldModel.name,
        prompt: fieldModel.placeholder,
        mandatory: fieldModel.requiredMark,
        state: self.validatedOptionalBinding(
          to: \.validatedString,
          in: \.mainForm.fields[fieldModel.path],
          default: state,
          updating: { (newValue: String) in
            withAnimation {
              self.controller.set(newValue, for: fieldModel.path)
            }
          }
        )
      )
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .padding(bottom: 8)
    case .totpSecret(let state):
      FormTextFieldView(
        title: fieldModel.name,
        prompt: fieldModel.placeholder,
        mandatory: fieldModel.requiredMark,
        state: self.validatedOptionalBinding(
          to: \.validatedString,
          in: \.mainForm.fields[fieldModel.path],
          default: state,
          updating: { (newValue: String) in
            withAnimation {
              self.controller.set(newValue, for: fieldModel.path)
            }
          }
        ),
        accessory: {
          if self.controller.canNavigateToOTPScanning {
            AsyncButton(
              action: {
                await self.controller.scanTOTP()
              },
              label: {
                Image(named: .camera)
                  .tint(.passboltPrimaryText)
                  .padding(12)
                  .backgroundColor(.passboltDivider)
                  .cornerRadius(4)
              }
            )
          }
        }
      )
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .padding(bottom: 8)
    case .list(let state):
      FormTextFieldView(
        title: fieldModel.name,
        prompt: fieldModel.placeholder,
        mandatory: fieldModel.requiredMark,
        state: self.validatedOptionalBinding(
          to: \.validatedString,
          in: \.mainForm.fields[fieldModel.path],
          default: state.first ?? .valid(""),
          updating: { (newValue: String) in
            withAnimation {
              self.controller.set(newValue, for: fieldModel.path)
            }
          }
        )
      )
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
      .padding(bottom: 8)
    case .plainLong(let state):
      textField(for: fieldModel, state: state)

    case .note(let state):
      VStack(alignment: .leading, spacing: 0) {
        textField(for: fieldModel, state: state, customTitle: "resource.edit.note.content.title")
        Text(displayable: "resource.edit.note.content.disclaimer")
          .font(.inter(ofSize: 12, weight: .regular))
          .foregroundColor(.primary)
          .padding(.top, 8)
      }
      .padding(.vertical, 8)
      .backgroundColor(.passboltBackgroundGray)
      .cornerRadius(4)

    case .password(let state, let entropy):
      VStack(spacing: 4) {
        FormSecureTextFieldView(
          title: fieldModel.name,
          prompt: fieldModel.placeholder,
          mandatory: fieldModel.requiredMark,
          state: self.validatedOptionalBinding(
            to: \.validatedString,
            in: \.mainForm.fields[fieldModel.path],
            default: state,
            updating: { (newValue: String) in
              withAnimation {
                self.controller.set(newValue, for: fieldModel.path)
              }
            }
          ),
          accessory: {
            AsyncButton(
              action: {
                await self.controller.generatePassword(for: fieldModel.path)
              },
              label: {
                Image(named: .dice)
                  .tint(.passboltPrimaryText)
                  .padding(12)
                  .backgroundColor(.passboltDivider)
                  .cornerRadius(4)
              }
            )
          }
        )

        EntropyView(entropy: entropy)

        AsyncButton(
          action: {
            await self.controller.navigateToAdvancedPasswordGeneration(for: fieldModel.path)
          },
          label: {
            HStack(spacing: 16) {
              Image(named: .cog)
                .renderingMode(.template)
              Text(displayable: "resource.edit.password.advanced.title")
                .text(font: .inter(ofSize: 14, weight: .semibold))
              Spacer()
              Image(named: .chevronRight)
                .renderingMode(.template)
            }
            .foregroundStyle(Color.passboltPrimaryText)
            .frame(height: 56)
            .padding(.top, 8)
          }
        )
      }
      .padding(bottom: 8)

    case .pinCode(let state):
      VStack(spacing: 4) {
        FormSecureTextFieldView(
          title: fieldModel.name,
          prompt: fieldModel.placeholder,
          mandatory: fieldModel.requiredMark,
          state: self.validatedOptionalBinding(
            to: \.validatedString,
            in: \.mainForm.fields[fieldModel.path],
            default: state,
            updating: { (newValue: String) in
              withAnimation {
                self.controller.set(newValue, for: fieldModel.path)
              }
            }
          ),
          filter: { $0.filter { ("0" ... "9").contains($0) } },
          accessory: {
            AsyncButton(
              action: {
                await self.controller.generatePinCode(for: fieldModel.path)
              },
              label: {
                Image(named: .dice)
                  .tint(.passboltPrimaryText)
                  .padding(12)
                  .backgroundColor(.passboltDivider)
                  .cornerRadius(4)
              }
            )
          }
        )
        .keyboardType(.numberPad)
        AsyncButton(
          action: {
            await self.controller.navigateToPinCodeAdvancedSettings(for: fieldModel.path)
          },
          label: {
            HStack(spacing: 16) {
              Image(named: .cog)
                .renderingMode(.template)
              Text(displayable: "resource.edit.pin.code.advanced.title")
                .text(font: .inter(ofSize: 14, weight: .semibold))
              Spacer()
              Image(named: .chevronRight)
                .renderingMode(.template)
            }
            .foregroundStyle(Color.passboltPrimaryText)
            .frame(height: 56)
            .padding(.vertical, 8)
          }
        )
      }
      .padding(bottom: 8)

    case .selection(let state, let values):
      FormPickerFieldView(
        title: fieldModel.name,
        prompt: fieldModel.placeholder,
        mandatory: fieldModel.requiredMark,
        values: values,
        state: state,
        update: { (string: String) in
          withAnimation {
            self.controller.set(string, for: fieldModel.path)
          }
        }
      )
      .padding(bottom: 8)

    case .readOnly(let value):
      // plain text without the input frame, as on the details screen
      ResourceFieldView(
        name: fieldModel.name,
        content: {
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
        }
      )
    }
  }

  private func textField(
    for fieldModel: ResourceEditFieldViewModel,
    state: Validated<String>,
    customTitle: DisplayableString? = nil
  ) -> some View {
    FormLongTextFieldView(
      title: customTitle ?? fieldModel.name,
      prompt: fieldModel.placeholder,
      mandatory: fieldModel.requiredMark,
      encrypted: fieldModel.encryptedMark,
      state: self.validatedOptionalBinding(
        to: \.validatedString,
        in: \.mainForm.fields[fieldModel.path],
        default: state,
        updating: { (newValue: String) in
          withAnimation {
            self.controller.set(newValue, for: fieldModel.path)
          }
        }
      ),
      textFieldMinHeight: 100
    )
    .focused($focusState)
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        HStack {
          Spacer()
          Button(
            displayable: "generic.done",
            action: {
              self.focusState.toggle()
            }
          )
          .foregroundStyle(.blue)
        }
      }
    }
    .textInputAutocapitalization(.sentences)
    .padding(bottom: 8)
  }

  @MainActor @ViewBuilder private var actionButtonView: some View {
    with(\.isLoading) { isLoading in
      PrimaryButton(
        title: self.controller.editsExisting
          ? "resource.form.update.button.title"
          : isInExtensionContext
            ? "resource.form.create.and.fill.button.title"
            : "resource.form.create.button.title",
        isLoading: isLoading,
        action: self.controller.sendForm
      )
      .backgroundColor(.passboltBackground)
      .padding(16)
    }
  }
}

#if DEBUG
internal struct ResourceEditView_Previews: PreviewProvider {

  internal static var previews: some View {
    createPreview(
      ResourceEditView.self,
      with: ResourceEditViewController.previewContext
    )
    .wrapInNavigationStack()
  }

  internal static func makeSnapshotPreview() async -> some View {
    await createSnapshotPreview(
      ResourceEditView.self,
      with: ResourceEditViewController.previewContext
    )
    .wrapInNavigationStack()
  }

  internal static func makePasskeySnapshotPreview() async -> some View {
    await createSnapshotPreview(
      ResourceEditView.self,
      with: ResourceEditViewController.passkeyPreviewContext,
      using: ResourceEditViewController.passkeyPreviewDependencies,
      ready: { (controller: ResourceEditViewController) async -> Void in
        _ = await controller.viewState.current
        // show what is editable in advanced settings
        controller.showAdvancedSettings()
      }
    )
    .wrapInNavigationStack()
  }
}
#endif
