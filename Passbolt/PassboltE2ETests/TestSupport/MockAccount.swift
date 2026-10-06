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

internal struct MockAccount: Encodable {

  internal let userID: String
  internal let domain: String
  internal let username: String
  internal let password: String
  internal let firstName: String
  internal let lastName: String
  internal let avatarImageURL: String
  internal let fingerprint: String
  internal let armoredKey: String
}

extension MockAccount {

  internal var plistArgsEncoded: String {
    "<dict><key>userID</key><string>\(self.userID)</string><key>domain</key><string>\(self.domain)</string><key>username</key><string>\(self.username)</string><key>firstName</key><string>\(self.firstName)</string><key>lastName</key><string>\(self.lastName)</string><key>avatarImageURL</key><string>\(self.avatarImageURL)</string><key>fingerprint</key><string>\(self.fingerprint)</string><key>armoredKey</key><string>\(self.armoredKey)</string></dict>"
  }
}

extension MockAccount {

  /// Primary account used by every scenario. Its data is provided entirely through the test runner environment,
  /// either as the `automation` account of `PASSBOLT_TEST_KIT` (see `E2ETestKit`) or, when the kit does not hold it,
  /// using the same variables as the Android instrumented tests (see `README.md` of passbolt-android):
  /// `PASSBOLT_TEST_USER_ID`, `PASSBOLT_TEST_DOMAIN`, `PASSBOLT_TEST_USERNAME`, `PASSBOLT_TEST_PASSPHRASE`,
  /// `PASSBOLT_TEST_FIRST_NAME`, `PASSBOLT_TEST_LAST_NAME`, `PASSBOLT_TEST_KEY_FINGERPRINT`,
  /// `PASSBOLT_TEST_ARMORED_KEY_BASE_64` and optional `PASSBOLT_TEST_AVATAR_URL`.
  internal static var automation: Self {
    if let account: Self = testKitAccount(named: "automation") {
      return account
    }
    let environment: Dictionary<String, String> = ProcessInfo.processInfo.environment
    guard
      let armoredKey: String = flattenedArmoredKey(
        base64Encoded: requiredEnvironmentValue("PASSBOLT_TEST_ARMORED_KEY_BASE_64")
      )
    else {
      preconditionFailure("PASSBOLT_TEST_ARMORED_KEY_BASE_64 is not a base64 encoded armored PGP private key.")
    }

    return .init(
      userID: requiredEnvironmentValue("PASSBOLT_TEST_USER_ID"),
      domain: requiredEnvironmentValue("PASSBOLT_TEST_DOMAIN"),
      username: requiredEnvironmentValue("PASSBOLT_TEST_USERNAME"),
      password: requiredEnvironmentValue("PASSBOLT_TEST_PASSPHRASE"),
      firstName: requiredEnvironmentValue("PASSBOLT_TEST_FIRST_NAME"),
      lastName: requiredEnvironmentValue("PASSBOLT_TEST_LAST_NAME"),
      avatarImageURL: environment["PASSBOLT_TEST_AVATAR_URL"] ?? defaultAvatarImageURL,
      fingerprint: requiredEnvironmentValue("PASSBOLT_TEST_KEY_FINGERPRINT"),
      armoredKey: armoredKey
    )
  }
}

extension MockAccount {

  /// Second account (Betty Automated) used by scenarios covering multiple configured accounts.
  /// Its data is provided as the `secondary` account of `PASSBOLT_TEST_KIT` (see `E2ETestKit`) or, when the kit
  /// does not hold it, its server specific data is provided through the test runner environment
  /// (`DOMAIN`, `USERNAME`, `PASSPHRASE`).
  internal static var secondary: Self? {
    if let account: Self = testKitAccount(named: "secondary") {
      return account
    }
    let environment: Dictionary<String, String> = ProcessInfo.processInfo.environment
    guard
      let domain: String = environment["DOMAIN"],
      let username: String = environment["USERNAME"],
      let password: String = environment["PASSPHRASE"]
    else { return .none }
    guard let armoredKey: String = flattenedArmoredKey(base64Encoded: bettyArmoredKeyBase64)
    else {
      preconditionFailure("Betty Automated armored key is not a base64 encoded armored PGP private key.")
    }

    return .init(
      userID: "8a774f7b-c639-4540-b429-e7a9f07601e5",
      domain: domain,
      username: username,
      password: password,
      firstName: "Betty",
      lastName: "Automated",
      avatarImageURL: defaultAvatarImageURL,
      fingerprint: "A754860C3ADE5AB04599025ED3F1FE4BE61D7009",
      armoredKey: armoredKey
    )
  }
}

extension MockAccount {

  private static let defaultAvatarImageURL: String = "https://picsum.photos/300/300.jpg"
  private static let armoredKeyHeader: String = "-----BEGIN PGP PRIVATE KEY BLOCK-----"
  private static let armoredKeyFooter: String = "-----END PGP PRIVATE KEY BLOCK-----"

  /// Account of the given name from `PASSBOLT_TEST_KIT`, `nil` when the kit is not set or does not hold it.
  private static func testKitAccount(
    named name: String
  ) -> Self? {
    guard let account: E2ETestKit.Account = E2ETestKit.current?.accounts[name]
    else { return .none }
    guard let armoredKey: String = flattenedArmoredKey(base64Encoded: account.armoredKeyBase64)
    else {
      preconditionFailure(
        "\(E2ETestKit.environmentKey) account \(name) user_private_armored_key_base64 "
          + "is not a base64 encoded armored PGP private key."
      )
    }

    return .init(
      userID: account.userID,
      domain: account.domain,
      username: account.username,
      password: account.passphrase,
      firstName: account.firstName,
      lastName: account.lastName,
      avatarImageURL: account.avatarImageURL ?? defaultAvatarImageURL,
      fingerprint: account.fingerprint,
      armoredKey: armoredKey
    )
  }

  private static func requiredEnvironmentValue(
    _ key: String
  ) -> String {
    guard let value: String = ProcessInfo.processInfo.environment[key], !value.isEmpty
    else {
      preconditionFailure("Missing test runner environment variable \(key) - see `MockAccount.automation`.")
    }
    return value
  }

  /// Converts a base64 encoded armored private key
  /// into the flattened form expected by the managed (MDM) account configuration read by `MDMConfiguration`.
  /// Launch arguments cannot carry "-" and newlines, so the armor header and footer are dropped and every newline
  /// is replaced with a literal "\\n" - the application restores both when reading the account.
  private static func flattenedArmoredKey(
    base64Encoded: String
  ) -> String? {
    guard
      let data: Data = Data(base64Encoded: base64Encoded, options: .ignoreUnknownCharacters),
      let armoredKey: String = String(data: data, encoding: .utf8)
    else { return .none }
    let lines: Array<String> =
      armoredKey
      .replacingOccurrences(of: "\r\n", with: "\n")
      .components(separatedBy: "\n")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    guard
      let headerIndex: Int = lines.firstIndex(of: armoredKeyHeader),
      let footerIndex: Int = lines.firstIndex(of: armoredKeyFooter),
      headerIndex < footerIndex
    else { return .none }
    var bodyLines: Array<String> = Array(lines[(headerIndex + 1)..<footerIndex])
    while bodyLines.last?.isEmpty == true {
      bodyLines.removeLast()
    }
    // leading "\\n" ends the header line, the body keeps the blank line which separates armor headers from data
    return "\\n" + bodyLines.joined(separator: "\\n") + "\\n"
  }

  /// Armored private key of Betty Automated,
  /// in the single line base64 format of `PASSBOLT_TEST_ARMORED_KEY_BASE_64` shared with the other platforms.
  private static let bettyArmoredKeyBase64: String =
    "LS0tLS1CRUdJTiBQR1AgUFJJVkFURSBLRVkgQkxPQ0stLS0tLQoKbFFkR0JGV1ZJRkVCRUFETmY5aVlnRVZWeEhBUTA2WFRFdHgya3BtOWpXNGtpd0JVZUp4REVXblVQQUNFVzBRbgo4cUErV0FBTWVGcHB4R0lqa3hXM2x5SStUZlYwQ2NsdzdoNUdUU01sU2xJb3NyTnFGUkR2ai9xOGdoWkxBY2N5CjVyY3BIZkx3SGRtR1IrUzRxekN4ZkpROXJrQmRaUWtkZTRMcFJEbWJ4MUVrRmVlZDFGWHdvTnV4RmZwN2NCb28KL1o1aWYrbWYrNnBuMW9MQXk0N1BsQVNZbHRQdnRqL3BLM1pOQmF0UHo1dmZCVlJqVEg5VXJkWEs4WmpuV3lwdwpBQ2xuN3BlMXZ6NW1BbU5KZHBQaHh2QU1YTXg5eldFb29rWVFGQ2FlT0tJOXQ2dDVMWDlWbjJ3QWZIcUxWOTRQCjh0cnJCUkhZZ0FqTUkvZklvT1h4Y1NCRUJNOThBZUpNZ01qd1E0L1AxbzBidkFoeGl0TkNJZ3FlTHRXMmJSNFcKRys4U0Y2QUxjWk0xa0d0OGEwRFNDOVg4ZHRIcEtTdm9DVDdHZ0NYdHVNbDFncHRqcHJ6SG5NMXRoaFNYWnlGSQptVk0zZTk5TUMxMDFKRzFwUXBteUM5MUt5SFBXY3daRS91Z0laVHNKUXdTalBlTEhjR2JwKzVjTE9XQXJINjRZClZkaVVrUTBTd1BkQjF0c1V2ZmVrb05CV1FnQ05BTDl5RlRYT3N4Tk05QXNaK3I1NWtRdnAzdm9NZHQ0OW42ejEKOVA2c1ZhUGEzKzd5ajFXNUxCSVYwc3RneGl4YlhCQlRuQXgxOVIrMjNGbm1lY2ZIWUg4Y0lpRndKc1lXc0FZQgpDR0Z6aFA5a1l6VTdJbzZUWEFaMDNMWTlLR1pXMWFSaFpUVXVZK0pFcldGWXIvRCs5c2taNUdFMWJRQVJBUUFCCi9nY0RBdnBkTE1ONTgrZEI1RmYyNmlEQlpaOXFkN2dxSFNmeTJoTGErVStNMTBRbWhBdWduYUF5bngreTM2R0MKaHRkMXdTWEc2bVN0UjlJRURGa2diU3VaRkdXa1hPdnZ0NWdab0tVeDZqTGtvTWl5N1Z1YkJ3bGh5UmI2SmNqSgp5SEpmVnE2dVZxcnh2YlVpOWxpaFBhdDdBK2UwNWI3Um9zY1pFek8zVGMxb2JkelRheHR2akZXdmFoVDhTaE9BCjB1STRhZ0ZFVG5XQmxtMk9jdU9NcEJZaGJmdDJzS2pyZk82UG00T3NWOGQ1THgyaGZpWlErOXVNc29UTnBvMlcKKzNzQXpjcmNHM2pCR29LTTZwbmVtYmdjMEM5bERmWTBaY0FJbFhsaFNjRzJwa2ZyajJJMjJHeXE3TG4vb0FFTgpTenF3d3dDYTVPOWE0L0NYcG9SWnRBWWV1N2xkak9YTVdSTy9PTzNTaE94L0FCSnJnUHgxUVFBNUd1azJ3NWRsCmtDYzJTbmRxNTA4S3dHWTZEblR6VjB5bmZwVzZleDQ0UFlvcG1JN2JnbUFxUmMwZnF6MkUzc28ydloyTFBtQkQKa2VIZHQwVTQwN3p1VGQvaEoxR09Gc0xUSlora3NWT0pjWXlZUVFiU2NTMkVsamw0Rzl4djJpSVF0K3hPN3czTgpxZ2E4b0hMNUwyUDNCS0M3UXh6b0h5aTFoOWdWMHBHQk4wamdUbU12anAxQURJMnVtZXdsbk5OVUNHcXBIenNlCm1ZNkpTTCtrRG0wazNXNW1zTGdHdEpHZStYNldBUU5ROCsrT0YvVGRWSll6dldidEVud05rWUJqb3Bja0xXdlUKS1VqY2g2TXFyQ3NoZGh2b1RXNXhBejJUcmc1TDU1TGI2NmI2U3M2S1RIK214Z1R5dHd3Slkwd3Q0TFVDdW41UQpxT1RtYWI1Q1ltVEdpZkhMa3Z4cTU0OEVmaEFWK1RxUThPMUJHMnVoNXFicGxZWGtZamV0L0dTV1lvUHJTQ0JoCjBxTnNoYTJmaWpsMlNNWFpVMW1iTStLdW1FcHVnVTdjUVhHd1daVnRPbEs5S2ZmVnZEako2VURTTll4ZFRqTW8KQVBDOEhKdVgwMUF5NkZQMVNLaS9SSVBSdmg1TTRWTU83ZDlPSFhUMDFkUFY4aTE0L256TkhvZlhGV21XR21ldgpJb0N0enNXNkVrU2JDQ3JqVDQveXpTK3lzUWJyNWozSlBxYVNNSmVUQkx6UWV2elkzZm5qWjZlLzQwbUNXbHpkCjNOM1ErVjg2Z3BrYzdHS2ZRVU9MSXpmZkoxUkhTQmZaQkxNSVdUbWQ2U2ZuTlFzQlg5eDVRT3E2TUJnLzNkbDkKdm0vODFuc1FSSC8wTWgyTkVqYkU1NHBrSTNPQXhyY0FkNXpxdmtUOGRqVDVvaVdOa0poaFZnSzBRU1lQY0dZSAptVmZnWjA4dEc0R0VHK21OZzZvOU1iV29wYk1yVEFBN3BSY0NlZVJ0TTJvR3RxSlpCSUdOWFhubjU0dVdMdTQwClpIcFRjTm1Zd1d1VXFaRzVxYzFzTTliQkZyN2RsZTNiSk1iWjVuUzA2aTkxK2tSdDdSWHhQbU8yM2dNY01xVFMKVHpuNEhkcnE1elIwZDFjNENxb09aQTFJVkRZakQveXc4WG1DVi9LbUR3c2hpVE5pK09QU2JidGlHejNGMkRZawpMUXByVTVEbUlJQ1lHMEZhTWcwQ2lsRlVvSEZKZ1dFQ290STg5SGtheWJud29ab0dId1ZmM3F4MDZjUHNjWjlRCnZUU3hvZWxVNlZlNkl4SVJKY2V0WXZIZGFBaGR0VHNoZTErNWxJTGI2ZW5nblRIR3RJbDRnS3psNlo2OXJpZzkKR0M3ekllSkdpSG40N2JyNWM5UFhDWk5oSHR0NGMrME52UXFneVZJZ0tnbmQyc2RTUjYycThsRmJicUliZDR2bwo5ZDgrbEVkc1pGNnBIYU14QWhZR0ZBQmJtQ0pDZFdFUXhOS0lnNnppQWhBZ1pCbUt1S1JVZUhvbTAvWm1VYkRpCnR6ZU9FUmdqZ0Z3aTJqNzhxU2pTbjByWm5rVFlWRFBnTGFqTEJPNk5JYmRFU3FDYmNkdUYxTG9aaXlXQVgzb3MKUmlNV1R5TWorc3k0dHhMK1J1QmJBaGpZcW55aDlNK2xPRlA5VGxQeXJTdDhWcExObzlmVkVGcDRFeFY5VlEyLwp2WXdoR1VQOEhEbnhTY2hYMTRFMXNubm1MN21YS3oxSlJQY0p0SmxRRE9RYjM2QThMZ1hTNVpxMmpRdmsvVmQyCi9vTXUwcjdRdzQwdHhHelFLemRjdEhLRE90c3A2UXljbTdQYWJ4UEQveGh6Ujc5eVJyWHVPaXkwSkVKbGRIUjUKSUVodmJHSmxjblJ2YmlBOFltVjBkSGxBY0dGemMySnZiSFF1WTI5dFBva0NUZ1FUQVFvQU9BSWJBd1VMQ1FnSApBd1VWQ2drSUN3VVdBZ01CQUFJZUFRSVhnQlloQktkVWhndzYzbHF3UlprQ1h0UHgva3ZtSFhBSkJRSmRHNXNJCkFBb0pFTlB4L2t2bUhYQUpMdUVRQUpreEt5N3Jvc2JTYnp2azdEaDZLOFpCb253SkswOFlCb2FHT0I0ZzFTY1IKWllzQUY5d1lBcGlGUUo1RjRwanF3UklUNFNOTHVLQjZxdU13VFpqVmFHOVNDKzRJN1BXN3dTSlhpeVI1N0NwWApSeDlsSFJUWWRiMmZCcWsvME0ya1JXTmcrZHhPeUc5dGhwVE1YMzFFS1BtVEdsekxoVlozODZkcHh0NVlZWGJCCnl1ekxwZjNPeHVRRE1mR09yUVI4ckptMStlWGYrQXhXRm92VGEvdEQwNjFQUCsyalJ3cytlYlJoSjhLbDMzWDUKT2oyOWRDelB3SGs0QVk2KzRRbmNtTE12ZlFUL0Z6U3Fvajh5Zm8yMHhLeWhqZGRrZTNuVnp6S0MxWGs5cTh3RQpwZldTMm5lRmRINnA5ZWd6TGwrUlB6U0UyN3lCN0kzY2R4R05oWkpxei9TVlhxMnppUmtXdW10c2ZwZHZiUTdTCnkySTJzUFFRemhuYUZTRkJPRDc4ZzZQMHQ3SUdMNWVsSEhwTFYvYlRxN2FQZ09VUnk4dHdVSlNybEVkaXB6d0IKK04wbXhvTGUzMEdTWWp6TUlBazB6NnJYa1FDUmlGVjk3T2ZJdk1xM1pxOUFCSC90RmdTVzNnZGZhWjhocmZ5OAppcU9YK0Z3aUFnNFZHRXNiOXo1cU13YlNMdkhDM2x0OSs1bXhmQ280RmtnOU5MMUVwaU9iQW5UTk5SdE5IRmc0CjBGSGQxME1GOE1PYmY5dGh5ZCtvbVVDa2tSMEhOMTZhL3RLMWczbFRyNWhlUEdiQVRjbEh2NkgxcjRaaUZEaXYKcWtHTFZEeWZyMmM1SzFETCtLU0JDcmgzT3VYRFNOaWhOeXg5aUZ6VzhNRGNhbjI1N29KVnRHZjVTZ2pyVXkyYgpuUWRHQkZXVklGRUJFQUM3eTViK0ZMbmR4TjNxZVE3anFDWElUa3c1NmNZSEJmcUd6N2ZjNVVOVlpMQmttUTdkClQ4N3JGV3lsNzVLVXhsajVzcWdPVXVzaVBtb1EwVzUwREJXYXI1QzR0VDVCTVRydmNVUGxJVmsvVU81TjdZZU8KaWplelRHWXQxQkI2QVFJSmtHZUpiQ2N1Yk9tWHoyakMxdXVXTDZHVTN2eFZoaDdNanA2LzFaUDhsSkJGWGdZZwpQRnMrTngxNHNrMkt6T2x3bEhHZnRKVktpQmhySDRid0tNWTVsRXZSbEFDYXFHTFRIODBsTHRUYVNJL29IQTVzCjBZL1Z0T2JBZ0ZycFVYUTFZTFR2R2RRTW5lUlhSSTVQWG9TeEh3Yi9RZTZyVUJoN3RPOG9EREx3RFRIeUIzMTgKdThpTkk1WXZTK3c2OVVUTWEySGUxbG1PWXdTSEFybG1rRG52U0FRbU1PejNOanBZS2RIaXFZU2l3ZDFraG9IcwpNYjdQSUdiUWJpeTRrQUF5d2dNNklGM0lncWR0QkVBdDZBYUsxWEMvY2dkTjlFcG9rTk1Hc1FaMHg2NFRTNGN5CnRIZTlBeFlNQlNQWnpwUlhZNnNkNCttNXhsZ3NpUFhXemJHV0dHbHQvYmFyZUVpbm1ORG1xeWJYOWNxaEs3SmEKNWpNQlVncWo3c29NSCtzc0J1MVN5dWRGcjlpeURESUN0cXJrMW9Gd2k5M3pWb08yaXpFcHM3VVBjRUpaK3JaTwpRZEhCTlZIOCtFamxFblhMZi9ydjdWRDVLN1cvWXlyRC9ESitNZ3h5S2hsd05KSVJsY05YT2o3d25tWWdiZlBoCnlSWnhqc3ZBQzdUM0pYOUZGMlI0Kzh6RjdRYlA5OTFRL1ZXM2huUmJWeTQ3QStzall3SCtDY2xxS3dBUkFRQUIKL2djREFob2o4VC9VRmozcDVDTzBYWERaYTZkV2JoUk54UVlzdllNMnJFNU8xQ1E0WkljYU0wVlUxT2xDbS85QQoyTTA2dndFVzlQaDc0U2Zjdy9USHQwcU9rUjBSNUtLNEFDKzYwbmZkMk8zTzdWYjRIYkZ6NUtMV1pDeWhCeEY3CktNQ2IwMU9FWHlqUjlQVXdmTmR1eGwrVXdONk1MRHZZSytva2dPV0dxQVdMZ0JwYlUxQ1R3dnFMQmE0VW41Tk8KN3NtT0pORDNEVjJ6UnREaFV3VlJvdmlSN1ZLWSs2a2pFYWI0Nm5UWkVGSXhGWnI5NDIzeWo3OW5XQXlreWJFRQp5TG9xZzd2STJCSkJqbE55UnhjSTJFWmhVS1p6NEtrUTI1RVFYQkpJcUd3eFNkRSt4OEFxVDkxZzRhN0NCeCtmCndVa0VsU0k0VlRCWkd1eTlhN3p4T3QyZVEwczc5a29mb2dhM1RxcitQT3g0djdMdnVITktOaHdjZ3hDVGNueXMKQWljQXY0ZERxWXk2VXZJRGdsbjlzTkIrYS85bVhsVVdudnZTTCtKTlpick03b1FSYXVqeFVBWDgwTlphTVg3VQpEQStXcGE1Y3BXRTBld2lRQW5YSVlQRHFmMXFJbkl5QW5WTkRuQk51eldtWVk1OTcxT1Z2MUp2bGsweE1sN3gwClNNMkpOS1I5Y3R4TzV5U2xsaURtcmViT25LWVBQR3k5RTRxQXBZcnlRV3ZYZGxjSkNVbTBZdFJPNUFkbCtBcGYKYlRZaHNJL1haS3ZDTjcrRzNGZWNHQTFZTTkrZCsyRnNMa0ZyclJBdnFra1ZiR0tRTXhCaS8vU3Ezc0V5Y1VyeQo3VXhJZkdjMGg5WTFRU1VMYk9uMXlteEsyR080SEI2a1MvU0VPZ0R3L1BJNFlqSXBLQ2JZMHZ4TWZNdlZGRjd2CmljVlR4QzYxQVpqSXBiWjVHUGlYNVJLcFZjQk56eHJRNis5RHVtUUJ2bU1EanhveEFnNkV0SGF4MUtCczhRRDQKbktwOERLRGRpTFZMU1V1M3JIZVMwUzM1bHUwVC82VUllQWhWSVpyV0VPVFJVWmkvTUliZm9KNFZpbjVjc1hBKwo4cEIxcTBUU0tyK3NiU3pzV1J4TkVIWWJKWWtvNjR0aSs1TzFobERiOXdORUJVZGllNE9iRlgwSDlOZ3N2LzBvCkl6Q3diU1BwM3F1SFR6VHRKVGNnSk9kWGNVemYzSVdMMjNQTjRESmkrOGJxRUxHcDQ4L1M4aTJVVGRsclh0S0sKUGEwZXZZYm9CM09xNGplbDVEemdUMVM3bElUODRaalRRTGZMOElPY00zMFM5ZjlGeHpTbVlUbUZ2L3lCNmFLSgphQ1ZMQ29RZzdvSnc1RjNOZEJoS2t5UTI3cUtubzdZNy8xc1BGNDJGbkF0b3h1OVZMSXNRZ0R5WEU4L1hNLzFKCmhrcVhubmI3eDJ3VWtpTEJlUVpIVkoveUtHaXlpemJleG1GZTZXNDA4VVEzQUM0YTUzbTBTdDJiUW43dnEyNTUKZHQ0R0l2cy9TZ0pZS0QyVkF4RXZzZWkvL3d1czVYZ0h2T1dINU5DV1hyU1krYjFUTks0Z25yd2hkSFBaVVo0SQo5dUhHL1RHbjFpZUExd21JUHYxdVh0TytDL0dCTTF0L2dLam9wR1hXS1p3Vi91Z3g2ZVBHZnNUZk1WZVlsNStpCk5VR0pQUGt3cU1sNGpselJLSk9Jbk1HaDNtVTdFdjBaM1QrZnhjVU1jcEpWT2F6ZTQ2Y1FlODVFaVl1Z0FYQ2YKNnBJMGdyOEZWaWdoWEZadUJTNGJUMWUyNUhLYWMzREwxYzV4ckM2UzFCUVJnZFBzTkVzTWZ6VXR2N3RjV0pOTQpjcHFsWEMwR2tLayswMjA4dDN5UStxb2xBNHhYdWRZSXAzTXY5UFRZU20xbWlnM3VDWTBYS2EyVDZlNjZ0cm5hCnZldDRjRitXbm1wc0ZiZW5aWkRmL3VHZkd4R1JBWFN0RjRQOXRoUVRGQ2JvcWRDWkZMNFY0UGg4WDdWR0NWencKRlFtRGsvcjVXTUNwK04rRVcxcDRTa3ZyeVpPeTRYYXhhOGFNU1FVRXk3NTBpYnFFalp5M2tNTC94SExyd3B4MwpIT1BBRE4rZzdXMUV3K1pNYkFDNVZhb0x4Z1M4NFZ5TzM2Q0NGT2ZabjUvUVZXQ0wwM2xqckhyclYyM0JEWHYwCjBVQ0JLd0ZOVGtQTDROWG0vaitzdnRvZEo4TUMzQVNxZ0o1dkUvS25MWVlUWktrb2JyQXVmQU5SQkhGcUtvVW8KSG1XalUrQWFTVU5aQnh5Q2NKME1hMUpHRW9uc0RpZ25jV1NEeEwyT3hUaTZGK1o5amdqQUo2bUpBallFR0FFSwpBQ0FDR3d3V0lRU25WSVlNT3Q1YXNFV1pBbDdUOGY1TDVoMXdDUVVDWFJ1YklBQUtDUkRUOGY1TDVoMXdDWjdmCkQvNGptbXBwYkFpRnFGb0RIMW9wSXFRSWZUUDhYNzhXT1JOcWxoWVF4NmhicDZGV1dMbDNtZnoxL0dVYTRZSysKOEs3NU9sMkpZcld4MW9yNkt2Yy80SElWOVpmc1k5NTNGaCtpY0svRlNVU2xrMnhjWSttTDJ6ZVlGSTE3Sk5hcwpjZEtDOFZRQ3p5RFNGMGJxaFdTVWFSQjJ4T08wdDR3dFZUZmh0bWQveVRuS0dKbHdsNWNldWhBUGVRVDBjVW1iCmV1UjFoQVA4emNxc0VkR1dwQnRKcDdpOWVlQVBnVDdEWEROU043aDN3YzVobXdhVnRad3UxcG0rUE9IMlpWY3kKSEFGTEFhSGRaL3B5RjFIRlo2MWcvTThLai93ZTVZV0thZGFNMi9QcnhkWVNBdzYvd1NUWldWdWVxNzBpbzVTQgpFNUtpbzFnaU1UZ2ZRV3BwNjhjWHBwaEZuL05tZzZMSTNScG9NQjYyS1g0QXpBSzdaN0dmdG4xUWpob0lKaWZkCmlORC9NMy9hZ29rbGhvTlAvTWMzK0VrdVUzMU9Iekl5RmFuc1I0amlsOUhJdW0wRGwrVlh5a1dqekY5TkpZMi8KZ1JNOTJoU291LzVZSU1VZ2ViMHlhcVlwN1FtN05mTnFmL0EvV1V3MWNpaEZVQ0NOQ1Q2L2xYY0JEdFpwdE1ESwp1b2lIdHM1U2pQYW82cXRrN2tackRVdTBGSjRveFZObzk1VzM1ZlMzS1JENHNGVTBTQjVFdEdsSFArQzUvaUdqCmdGS0x3MGpkSXk4QVptNWU0QjY2ZnEreVVJRHhFQ1BEK0Y0NHhKM2E0TkY5dUIzWlZPQUFCTzV5T25XWGhuL0MKQkY0K1pQNUE1Q0RFaVpqTFp0bmw2U1dYRDJCZzFWSkRnTjlJcUEyTmVIMVdQUT09Cj1HK1MwCi0tLS0tRU5EIFBHUCBQUklWQVRFIEtFWSBCTE9DSy0tLS0tCg=="
}
