# App icon assets

Source of the launcher, desktop and web icons. Everything here is generated
from one master: the Hesabi mark (invoice sheet + bars inside the ring) with
the new green/teal gradient, on a transparent background.

| File | Used by |
| --- | --- |
| `../images/logo.png` | Master icon: the mark on a white plate at 78% of a 1024 canvas. Source of the legacy Android mipmaps and the web icons |
| `../images/splash_image.png` | Transparent mark: the login screen logo tile and the native splash |
| `ic_launcher_background.png` | Android adaptive icon background layer: plain white plate |
| `ic_launcher_foreground.png` | Android adaptive icon foreground layer: the transparent mark at 62% of the canvas, inside the adaptive safe zone |
| `app_icon.ico` | Windows desktop build (`windows/runner/resources/app_icon.ico`, copied by the Windows workflow) |

Legacy Android mipmaps and the web `favicon.png` / `icons/Icon-*.png` are
generated from `../images/logo.png` by `dart run flutter_launcher_icons`
(see `flutter_launcher_icons.yaml`).

`web/icons/Icon-maskable-192.png` and `Icon-maskable-512.png` are not produced
by that tool: they are hand-padded copies of the mark at 78% of the canvas,
because Android and the PWA maskable slot crop the outer ring otherwise.
Re-apply the padding after any regeneration.

The white plate is deliberate: the artwork's paper is white, so the mark keeps
its own definition on any launcher background instead of floating on a
transparent square.
