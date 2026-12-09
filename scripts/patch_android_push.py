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


if __name__ == "__main__":
    main()
