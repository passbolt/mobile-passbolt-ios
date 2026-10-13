# Required backend resources

Everything the E2E suite expects to find on the Passbolt server, apart from the user accounts themselves.
Seed it once on a clean instance and the suite runs as-is.

Accounts referenced below:

- **automation** – primary account, `MockAccount.automation` (`PASSBOLT_TEST_KIT` → `accounts.automation`,
  or the `PASSBOLT_TEST_*` variables). Every scenario signs in with it.
- **secondary** – Betty Automated, `MockAccount.secondary` (`PASSBOLT_TEST_KIT` → `accounts.secondary`,
  or `DOMAIN` / `USERNAME` / `PASSPHRASE`). Signed in only by `MultipleAccountsMenuTests`, but it owns the
  read-only folder fixture.

Names are matched exactly (resources: case-insensitive `CONTAINS`), so they must be typed as listed, and no
other item visible to **automation** may contain one of them in its name - the first match is opened.

---

## 1. Server configuration

| Setting | Required state | Relied on by |
| :--- | :--- | :--- |
| Folders plugin | enabled | `Folder*Tests`, `HomeFilterTests`, `HomeFilterPersistenceTests` |
| Tags plugin | enabled | `TagsExplorerTests`, `HomeFilterPersistenceTests` |
| v5 resource types | enabled **and default** for creation | `CreateResourceFormTests`, `FolderCreationTests`, every scenario creating a resource |
| v5 `v5-default`, `v5-totp-standalone`, `v5-note`, `v5-pin-code` | enabled | create menu and advanced settings assertions (`FolderCreationTests`, `CreateResourceFormTests`) |
| v4 `password-string`, `password-and-description`, `password-description-totp` | enabled (not deleted) | the v4 fixtures in section 2 |
| Metadata encryption (shared metadata key) | set up, so v5 resources can be created | every scenario creating a resource |
| MFA for **automation** | disabled | `Login` flow has no MFA step |

v4 fixtures have to be created while v4 creation is still allowed - either before switching the default to v5,
or with v4 creation temporarily re-enabled in the metadata settings.

---

## 2. Static resources

Owned by **automation**, not shared, at the root level (no folder), **no custom icon** - the tests assert the
default icon of the resource type (`KeepassIconSet/key`, `…/password_with_totp`, `…/totp`).

Unless stated otherwise: password `TestPassword123!`, username `BettyAutomate`, URI `https://www.passbolt.com`.

| Name | Type | Fields the tests assert | Relied on by |
| :--- | :--- | :--- | :--- |
| `Simple password - v4` | `password-string` (no secret note) | URI, username, password; description `This test description is unencrypted this time` in metadata; **no** note | `ViewResourceDetailsLayoutTests`, `ViewResourceDetailsTests`, `ResourceContextualMenuTests`, `DeleteResourceTests`, `HomeFilterTests` |
| `Password with description - v4` | `password-and-description` | username, password | `ViewResourceDetailsTests` |
| `Simple Password (Deprecated)` | `password-string` | username, password | `ViewResourceDetailsTests` |
| `Default resource type` | `v5-default` | username, password; metadata description **and** secret note both non-empty | `ViewResourceDetailsTests`, `ResourceContextualMenuTests` |
| `Password with description and long note` | `v5-default` or `password-and-description` | username **`automate`**; secret note `Description is encrypted`; metadata description non-empty | `ViewResourceDetailsLayoutTests`, `ResourceContextualMenuTests` |
| `Password, Description and TOTP - v4` | `password-description-totp` | username; secret note `Description encrypted - password-description-totp` | `ViewResourceDetailsLayoutTests` |
| `Standalone TOTP` | `totp` or `v5-totp-standalone` | appears on the TOTP tab; any valid secret | `TOTPListTests`, `TOTPDrawerTests` |

Notes:

- `Password with description and long note` is described twice in `TestData.swift`
  (`passwordWithDescription` and `passwordDescriptonNote`). Both point to **one** resource; the values above are
  the ones actually asserted.
- `Simple password - v4` must allow deletion from the details menu (owner), but the test cancels the dialog -
  the resource is never deleted.

---

## 3. Folders

### 3.1 `Empty Folder`

| Owner | Shared with | Content |
| :--- | :--- | :--- |
| automation | nobody | nothing |

Relied on by `FolderCreationTests`, `FolderViewTests`, `FolderDetailsTests` (empty state, non-shared folder icon,
create button present).

### 3.2 `E2E Folders Tree`

| Owner | Shared with | Location |
| :--- | :--- | :--- |
| automation | **nobody** (every item inside included) | root |

```
E2E Folders Tree
├── E2E Alpha Subfolder           (exactly 1 item)
│   └── E2E Nested Subfolder
│       └── E2E Nested Resource
├── E2E Beta Subfolder            (empty)
├── E2E Alpha Resource
└── E2E Beta Resource
```

- Resources: any password type, with a username - the contextual menu must offer "Copy username".
- Must stay unshared: tests create a resource in it, and creating in a shared folder routes through the
  permission confirmation screen which `CreateResourceInFolder` does not handle.
- Search queries used on it: `E2E` (direct and nested items), `Beta` (direct items only), `Nested` (subfolder
  items only). No other item inside the tree may break that split.
- `E2E Alpha Subfolder` must hold exactly one item - its row is asserted to display `1`.

Relied on by `FolderViewTests`, `FolderSearchTests`, `FolderDetailsTests`, `FolderCreationTests`.

### 3.3 `E2E Read Only Folder`

| Owner | Shared with | Location |
| :--- | :--- | :--- |
| **secondary** | automation - **can read** | root |

```
E2E Read Only Folder
├── E2E Read Only Subfolder
└── E2E Read Only Resource
```

Both children inherit the folder permissions, so automation can read them. The permissions list is asserted to
show exactly the roles `is owner` and `can read`.

Relied on by `FolderViewTests` (shared icon, no create button), `FolderDetailsTests` (shared icon, permissions).

### 3.4 `E2E Large Folder`

| Owner | Shared with | Content |
| :--- | :--- | :--- |
| automation | nobody | 55 resources `E2E Large Item 01` … `E2E Large Item 55` (two-digit numbering), no subfolders |

More than one page (50) of items. Relied on by
`FolderViewTests.test_onTheFolderWorkspaceICanLoadMoreContentByScrollingToTheBottom`.

---

## 4. Groups

### `Only Betty Group`

| Members | Resources shared with the group |
| :--- | :--- |
| **automation** (member) and **secondary** | more than 50 (one page), each with a password |

- automation has to be a member (`UserGroupTestData.bettyGroup`: "Group the automation account belongs to").
- The group must be offered in the share recipient picker, so all its members need active accounts.
- Any resource visible to automation counts towards the 50+; they do not need specific names. Keep them out of
  `E2E Folders Tree`.

Relied on by `GroupsExplorerTests`, `ShareResourceTests`, `PermissionConfirmationTests`.

---

## 5. Tags

### `#automate`

| Kind | Carried by |
| :--- | :--- |
| shared tag (`#` prefix) | at least one resource visible to automation, with a password |

Tags cannot be created from the application, so this one has to exist on the server. Searching `#automate` on
the All items list must return results.

Relied on by `TagsExplorerTests`.

---

## 6. Data created by the tests themselves

Not needed for seeding - listed so it is not mistaken for fixtures.

| Item | Created by | Cleaned up |
| :--- | :--- | :--- |
| Resources with a date + random suffix (`iOSFavoriteTest…`, `iOSFolderCreateTest…`, `GroupsFilterTestiOS…`, …) | resource, folder, group, favorites scenarios | yes, at the end of each test |
| `iOSShareTests…`, `iOSConfirm…` resources | `ShareResourceTests`, `PermissionConfirmationTests` | **no** - accumulate on automation |
| `iOSTestResource…` / `iOSUpdated…` | `EditResourceTests` | **no** |
| `iOS TOTP …` | `CreateTOTPTests` | **no** |
| `Automated tests folder iOS` | `FolderCreationTests.test_onTheRootFolderWorkspaceICanSaveNewFolder` | **no** - a new folder every run |

Leftovers do not break the suite, but they slow the session refresh down over time - wipe them periodically.
