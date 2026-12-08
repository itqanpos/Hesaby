# Release signing (Android APK)

The APK published on the `apk-latest` release is signed with one key. That key
is the app's identity on Android: an APK signed with a different key cannot be
installed over an existing install, and nothing can fix that afterwards except
uninstalling (which takes the shop's local data with it).

## The key in use today

Read from the APK that is published now (`hesabi-v1.1.0-build114.apk`, v2
signature block):

| | |
|---|---|
| Subject | `C=EG, ST=Cairo, L=Cairo, O=ItqanPOS, OU=Mobile, CN=Hesaby` |
| SHA-256 | `13:20:2B:F5:5B:32:E7:06:4F:42:C8:FC:FD:33:F1:09:62:5C:59:18:A7:C5:39:16:22:78:AF:E0:FC:D1:31:CD` |
| Valid | 2026-10-13 → 2054-02-28 |
| Algorithm | RSA 2048 |

Do not create a new keystore for this app. A new key would orphan every
installed copy.

## Where it lives

The keystore file exists only as a GitHub Actions secret, base64-encoded.
Secrets are write-only: nobody can read the file back out of GitHub, including
the owner of the repository.

Repository secrets (`Settings → Secrets and variables → Actions`):

| Secret | What it is |
|---|---|
| `KEYSTORE_BASE64` | the `.jks` file, base64-encoded, one line |
| `KEYSTORE_PASSWORD` | the keystore password |
| `KEY_PASSWORD` | the key password (for a PKCS12 keystore this equals the store password) |

There is no alias secret: `.github/workflows/flutter_apk.yml` reads the single
alias out of the keystore with `keytool -list` and writes it into
`android/key.properties`. A keystore holding more than one key fails the build
rather than guessing.

## If you hold a keystore file and want to know whether it is this one

```bash
keytool -list -v -keystore your-file.jks -storepass 'the-store-password' \
  | grep -E 'Alias name|SHA256'
```

Compare the SHA-256 with the table above. If it matches, that file is the app's
release key: keep it somewhere you can restore from, together with its
passwords, and never commit it (`.gitignore` already covers `*.jks`,
`*.keystore` and `key.properties`).

## What the build proves now

`flutter_apk.yml`, for release builds only:

1. refuses to build if `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD` or `KEY_PASSWORD`
   is missing, with a message that says which one;
2. reads the alias from the keystore;
3. after building, runs `apksigner verify --print-certs` and fails if the APK
   is `CN=Android Debug`, or if the certificate's SHA-256 is not the pinned
   `EXPECTED_SHA256` in the workflow.

Step 3 is what makes a rotated or replaced secret impossible to ship by
accident: the build goes red instead of publishing an APK that nobody can
update over.

## Rotating the key (only on purpose)

Only if the key is compromised, and accepting that every existing install has
to be replaced by a fresh install:

1. Generate the new keystore and keep the file:
   `keytool -genkeypair -v -keystore hesaby-release.jks -alias hesaby -keyalg RSA -keysize 2048 -validity 10000`
2. Replace `KEYSTORE_BASE64` (base64 of the file, one line), `KEYSTORE_PASSWORD`
   and `KEY_PASSWORD`.
3. Update `EXPECTED_SHA256` in `.github/workflows/flutter_apk.yml` to the new
   certificate's SHA-256, in the same commit.
4. Tell the shops to uninstall and reinstall. Local data on the device does not
   survive that, so this is a last resort.
