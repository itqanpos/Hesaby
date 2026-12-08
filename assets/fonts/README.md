# Bundled PDF fonts

`Cairo-Regular.ttf` and `Cairo-Bold.ttf` are the Cairo typeface (weight 400 and
700), used for every PDF the app prints.

Cairo is licensed under the SIL Open Font License 1.1
(https://openfontlicense.org/). The files are the static instances Google Fonts
serves, so the app never has to download a font while a user is exporting.

`pubspec.yaml` must list `- assets/fonts/`. Without that line `rootBundle.load`
fails for these files and every PDF falls back to a font fetched from the
network at export time.
