#!/usr/bin/env python3
"""Wire Firebase Cloud Messaging into the generated Android project.

`android/` is not in the repository: both release workflows run
`flutter create --platforms=android` on a clean runner, so anything Firebase
needs has to be added after that step. This script does the two edits and
copies the client configuration in.

Usage:
    python3 scripts/patch_android_push.py <google-services.json>

The project is read from `android/` next to the working directory, which is
where `flutter create .` puts it.

Fails loudly rather than producing an APK that silently has no push.
"""

from __future__ import annotations

import json
import os
import shutil
import sys
from pathlib import Path

GOOGLE_SERVICES_PLUGIN = "com.google.gms.google-services"
GOOGLE_SERVICES_VERSION = "4.6.0"


def fail(message: str) -> None:
    print(f"!! {message}")
    raise SystemExit(1)


def insert_into_plugins_block(text: str, line: str, path: Path) -> str:
    """Adds `line` to the first `plugins { ... }` block of a Kotlin DSL file."""
    if line in text:
        return text

    start = text.find("plugins {")
    if start == -1:
        fail(f"{path}: no plugins block found")

    end = text.find("}", start)
    if end == -1:
        fail(f"{path}: plugins block is not closed")

    return f"{text[:end]}{line}\n{text[end:]}"


DESUGAR_VERSION = "2.1.5"


def enable_core_library_desugaring(app_gradle: Path) -> None:
    """Turns on core library desugaring in the generated Android project.

    flutter_local_notifications uses java.time and other Java 8 APIs that
    Android below API 26 does not have, and Gradle refuses to build without
    this flag. The android/ folder is recreated by CI on every run, so the flag
    has to be re-applied here rather than committed.
    """
    text = app_gradle.read_text()
    if "isCoreLibraryDesugaringEnabled" not in text:
        text += (
            "\n\n// Added by scripts/patch_android_push.py: flutter_local_notifications\n"
            "// uses java.time, which Android below API 26 does not provide.\n"
            "android {\n"
            "    compileOptions {\n"
            "        isCoreLibraryDesugaringEnabled = true\n"
            "    }\n"
            "}\n"
        )
    if "desugar_jdk_libs" not in text:
        text += (
            "\ndependencies {\n"
            f'    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:{DESUGAR_VERSION}")\n'
            "}\n"
        )
    app_gradle.write_text(text)
    if "isCoreLibraryDesugaringEnabled" not in app_gradle.read_text():
        fail("core library desugaring was not enabled")


POS_PRINTER_GLOB = (
    "hosted/pub.dev/flutter_pos_printer_platform_image_3-*/"
    "android/src/main/kotlin/**/BluetoothService.kt"
)
POS_PRINTER_GUARD = "if (bleScanner == null) return"
POS_PRINTER_PATCHED = "val bleScanner = bleScanner ?: return"

# 1.2.5 صلّح المشكلة بنفسه: بيقرا الاسكانر في val محلي قبل الاستخدام
# (`val scanner = bleScanner ?: return`). لما المقطع ده موجود مفيش حاجة
# نصلحها — وده مش فشل، والفرق بين النسختين هو اللي كان بيوقف بناء الـAPK.
POS_PRINTER_ALREADY_SAFE = "bleScanner ?: return"


def patch_pos_printer_smart_cast() -> None:
    """Reads the BLE scanner into a local so Kotlin can smart-cast it.

    flutter_pos_printer_platform_image_3 1.2.4 checks `bleScanner` for null and
    then calls a method on it. The Kotlin that ships with current Flutter
    refuses that smart cast on a delegated property, so the plugin does not
    compile. A local non-null val is the same behaviour with a cast the
    compiler accepts.

    1.2.5 already carries that local val, so there is nothing to patch there.
    The check below accepts either shape: patched by us, or already safe
    upstream. Anything else still fails loudly.
    """
    cache = Path(os.environ.get("PUB_CACHE") or (Path.home() / ".pub-cache"))
    sources = sorted(cache.glob(POS_PRINTER_GLOB))
    if not sources:
        print("   pos printer plugin not in the pub cache, nothing to patch")
        return

    for source in sources:
        text = source.read_text()
        if POS_PRINTER_PATCHED in text:
            continue
        if POS_PRINTER_ALREADY_SAFE in text:
            version = next(
                (part for part in source.parts if part.startswith(
                    "flutter_pos_printer_platform_image_3-"
                )),
                str(source),
            )
            print(
                f"   {version}: already reads bleScanner into a local, "
                "nothing to patch"
            )
            continue
        patched = text.replace(POS_PRINTER_GUARD, POS_PRINTER_PATCHED)
        if patched == text:
            fail(
                f"{source}: neither the bleScanner null guard nor a local "
                "'bleScanner ?: return' was found — the plugin source changed "
                "shape; check it before building"
            )
        source.write_text(patched)
        if POS_PRINTER_PATCHED not in source.read_text():
            fail(f"{source}: the smart cast patch did not apply")
        print(f"   patched {source.name} for the Kotlin smart cast rule")


def disable_lint_vital() -> None:
    """Stops the release build from running Android Lint.

    Lint crashes on a plugin's Kotlin sources with a NoSuchMethodError inside
    its own JavaDoc parser (a known lint/toolchain bug, not a finding about
    our code), and a release build has no business failing on a lint crash.
    Only the lintVital tasks are turned off; `flutter analyze` and the tests
    still gate the build.
    """
    root = Path("android") / "build.gradle.kts"
    if not root.is_file():
        root = Path("android") / "build.gradle"
    if not root.is_file():
        fail("android/build.gradle(.kts) is missing")

    text = root.read_text()
    if "lintVital" in text:
        return
    text += (
        "\n\n// Added by scripts/patch_android_push.py: lintVitalRelease crashes inside\n"
        "// lint's own JavaDoc parser on a plugin's Kotlin sources.\n"
        "subprojects {\n"
        "    tasks.matching { it.name.startsWith(\"lintVital\") }.configureEach {\n"
        "        enabled = false\n"
        "    }\n"
        "}\n"
    )
    root.write_text(text)
    if "lintVital" not in root.read_text():
        fail("the lintVital guard was not written")


def main() -> None:
    if len(sys.argv) != 2:
        fail("usage: patch_android_push.py <google-services.json>")

    source = Path(sys.argv[1])
    if not source.is_file():
        fail(f"{source} does not exist")

    # A malformed file here would only surface as a Gradle error much later.
    try:
        config = json.loads(source.read_text())
    except json.JSONDecodeError as error:
        fail(f"{source} is not valid json: {error}")

    project_info = config.get("project_info", {})
    project_id = project_info.get("project_id")
    packages = [
        client.get("client_info", {}).get("android_client_info", {}).get("package_name")
        for client in config.get("client", [])
    ]
    if not project_id:
        fail(f"{source} has no project_info.project_id")
    if not packages:
        fail(f"{source} lists no Android package")

    android = Path("android")
    if not android.is_dir():
        fail("android/ is missing: run `flutter create --platforms=android .` first")

    target = android / "app" / "google-services.json"
    shutil.copyfile(source, target)
    print(f"   copied {source} -> {target} (project {project_id}, package {packages[0]})")

    settings = android / "settings.gradle.kts"
    settings_text = settings.read_text()
    settings_text = insert_into_plugins_block(
        settings_text,
        f'    id("{GOOGLE_SERVICES_PLUGIN}") version "{GOOGLE_SERVICES_VERSION}" apply false',
        settings,
    )
    settings.write_text(settings_text)

    app_gradle = android / "app" / "build.gradle.kts"
    app_text = app_gradle.read_text()
    app_text = insert_into_plugins_block(
        app_text,
        f'    id("{GOOGLE_SERVICES_PLUGIN}")',
        app_gradle,
    )
    app_gradle.write_text(app_text)

    # Read the edits back: a silent no-op would produce an APK with no push.
    if GOOGLE_SERVICES_PLUGIN not in settings.read_text():
        fail("the plugin was not added to settings.gradle.kts")
    if GOOGLE_SERVICES_PLUGIN not in app_gradle.read_text():
        fail("the plugin was not applied in app/build.gradle.kts")

    print("   google-services plugin wired into the Android build")

    enable_core_library_desugaring(app_gradle)
    print("   core library desugaring enabled for flutter_local_notifications")

    patch_pos_printer_smart_cast()

    disable_lint_vital()


if __name__ == "__main__":
    main()
