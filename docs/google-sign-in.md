# Google sign-in

How the «الدخول باستخدام Google» button works on each platform, and the three
places that have to agree before it can work at all.

This page exists because the APK shipped with a Google button that could not
finish: it opened the browser, the user completed Google inside the browser,
and the app stayed signed out.

## Android and iOS: native, no browser

`AuthRemoteDataSource.signInWithOAuth` branches on the platform. On Android and
iOS it calls `GoogleSignIn.instance.authenticate()` and exchanges the returned
ID token with `client.auth.signInWithIdToken(provider: google, idToken: ...)`.
The OS draws the account picker, so no tab opens and nothing has to redirect
back into the app. Cancelling the picker is not an error and shows no message.

That path needs, in the Google Cloud project:

| Piece | What it is | Where it is used |
|---|---|---|
| Android OAuth client | package `com.itqanpos.hesabi` + the **release** signing SHA-1 | matched by Google on the device; the debug SHA-1 is not enough, the APK is release-signed |
| Web OAuth client | `--dart-define=GOOGLE_SERVER_CLIENT_ID=...` at build time | passed to the plugin as `serverClientId`; without it the plugin fails with `clientConfigurationError` |
| Supabase provider | the same web client id in Authentication → Providers → Google | verifies the ID token's audience |

The published APK is signed with the release key (see `release-signing.md`):

| | |
|---|---|
| Subject | `C=EG, ST=Cairo, L=Cairo, O=ItqanPOS, OU=Mobile, CN=Hesaby` |
| SHA-1 | `E2:7F:74:24:E3:EF:E9:81:47:F7:7F:B9:07:4F:E4:C1:0C:34:79:F6` |
| SHA-256 | `13:20:2B:F5:5B:32:E7:06:4F:42:C8:FC:FD:33:F1:09:62:5C:59:18:A7:C5:39:16:22:78:AF:E0:FC:D1:31:CD` |

If the key is ever rotated, the new SHA-1 has to be added to the same Android
client in the same commit that changes the pinned fingerprint in
`flutter_apk.yml`. Otherwise Google sign-in and Drive backup both start failing
with `ApiException: 10` (`DEVELOPER_ERROR`).

Drive backup uses the same SDK and the same web client id, so the two features
share one initialization: `core/services/google_sign_in_bootstrap.dart`. The
plugin wants `initialize` to run once per process, and one user can hit both in
the same run.

## Web

Unchanged: `signInWithOAuth` with the current page as `redirectTo`, and the
browser handles the round trip.

## Email links (confirmation, recovery)

The emails Supabase sends carry `io.supabase.hesabi://login-callback`
(`_emailRedirectTo` in `auth_remote_datasource.dart`). Two things make that
work:

1. The intent-filter that `flutter_apk.yml` adds to the generated manifest.
   `android/` is not in the repository — CI creates it with `flutter create` on
   every run — so the filter cannot be committed and is patched in instead.
2. That exact URL in **Supabase → Authentication → URL Configuration →
   Redirect URLs**. Supabase only redirects to a URL on that list; anything else
   silently falls back to the Site URL, which is how a mobile sign-in ended up
   on the web app in the browser.

`supabase_flutter` listens on incoming links itself (`app_links`), so no Dart
code is needed on this side.
