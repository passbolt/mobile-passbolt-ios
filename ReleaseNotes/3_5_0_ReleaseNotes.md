# Passbolt 3.5.0 release notes

## Added
- MOB-5206 Passkeys support
- MOB-5274 Trust Insights
- MOB-5287 TOTP autofill

## Improved
- MOB-5310 Add account name to account deletion confirmation

## Fixed
- MOB-5269 Fix keychain queries on error handling
- MOB-5549 Improve handling Duo MFA token storage
- MOB-5795 Fix displaying device logs in autofill extension and from login screen

## Security
- MOB-5266 Compare fingerprints when importing account
- MOB-5268 Block third party keyboards in application
- MOB-5547 Open database after MFA process is done
- MOB-5548 Apply authorization gate on startup error refresh
- MOB-5550 Avoid tabbar on MFA screen
- MOB-5552 Keep metadata key pin when the key is deleted
- MOB-5553 Trust only the metadata key shown in the dialog
- MOB-5554 Encrypt metadata with the validated key
- MOB-5555 Validate metadata key before sharing a created resource
- MOB-5556 Reject v5 resources with incomplete encrypted metadata
- MOB-5557 Fill AutoFill with the submitted credential after create
- MOB-5558 Verify own public key against the account fingerprint
- MOB-5559 Verify the signature of session keys bundles
- MOB-5566 Encrypt shared secrets only for confirmed recipients
- MOB-5567 Bind session credentials to the requesting account
- MOB-5571 Logout disabled users
- MOB-5629 Bind database operations to their session account
- MOB-5630 Restore navigation only for the same account
- MOB-5633 Require the passphrase for an already fetched resource secret
- MOB-5635 MOB-5665 Wipe passphrase on background when the setting is unknown
- MOB-5664 Close session again after removing account data
- MOB-5670 Safely handle invalid custom fields resource

## Maintenance
- MOB-986 UI tests for filters, tags and groups
- MOB-993 Account details and resource creation UI tests
- MOB-1002 Folder UI tests
- MOB-5190 Update localization setup
