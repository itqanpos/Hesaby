# App icon assets

Source of the launcher, desktop and web icons. Everything here is generated
from `assets/images/logo.png` (the 1024x1024 full-bleed master) so the icon
looks the same on Android, Windows and the web app.

| File | Used by |
| --- | --- |
| `ic_launcher_background.png` | Android adaptive icon background layer (same image as the master) |
| `ic_launcher_foreground.png` | Android adaptive icon foreground layer (empty: the artwork is in the background layer) |
| `app_icon.ico` | Windows desktop build (`windows/runner/resources/app_icon.ico`, copied by the Windows workflow) |

Legacy Android mipmaps and the web `favicon.png` / `icons/Icon-*.png` are
generated from the same master by `dart run flutter_launcher_icons`
(see `flutter_launcher_icons.yaml`).
