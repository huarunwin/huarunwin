"""Check and build with the project's pinned Flutter SDK."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[2]
OUTPUT = ROOT / "build/release/packages"
OFFLINE_DOCUMENTS = ("LICENSE", "assets/licenses/flclash.txt", "assets/licenses/concord.txt", "docs/privacy.md")


def verify_tray(assets, platform):
    groups = ("macos", "unix") if platform == "macos" else (platform,)
    for group in groups:
        for state in ((1, 4) if group == "macos" else (1, 2, 3, 4)):
            for scale in ((1,) if group == "windows" else range(1, 5)):
                folder = Path("assets/brand/tray") / group
                if scale != 1:
                    folder /= f"{scale}.0x"
                name = folder / f"status_{state}.{'ico' if group == 'windows' else 'png'}"
                if not (ROOT / name).stat().st_size or (Path(assets) / name).read_bytes() != (ROOT / name).read_bytes():
                    raise ValueError(f"Missing or stale proxy status icon: {name}")


def verify_documents(assets):
    for name in OFFLINE_DOCUMENTS:
        if (Path(assets) / name).read_bytes() != (ROOT / name).read_bytes():
            raise ValueError(f"Missing or stale offline document: {name}")


def run(*args, **kwargs):
    subprocess.run([str(arg) for arg in args], check=True, **kwargs)


def flutter_command():
    if os.environ.get("GITHUB_ACTIONS") == "true":
        executable = shutil.which("flutter")
        if not executable:
            raise ValueError("Set up Flutter with flutter-action before building")
        return [executable]
    executable = shutil.which("fvm")
    if not executable:
        raise ValueError("Install FVM and expose it in PATH")
    return [executable, "flutter"]


def flutter(*args):
    run(*flutter_command(), *args)


def setup():
    version = json.loads((ROOT / ".fvmrc").read_text())["flutter"]
    command = flutter_command()
    if os.environ.get("GITHUB_ACTIONS") != "true":
        run(command[0], "install", version, "--skip-pub-get")
    # A fresh Windows SDK prints bootstrap progress before any machine output.
    flutter("--version")
    result = subprocess.run([*command, "--version", "--machine"],
                            text=True, capture_output=True, check=True)
    installed = json.loads(result.stdout)
    if installed["frameworkVersion"] != version:
        raise ValueError(f"Flutter SDK must match .fvmrc version {version}")
    print(f"Flutter {version} verified ({installed['frameworkRevision']})")


def package(architecture):
    if architecture not in ("arm64", "amd64"):
        raise ValueError("macOS package architecture must be arm64 or amd64")
    info = json.loads((ROOT / "build/release/metadata.json").read_text())
    OUTPUT.mkdir(parents=True, exist_ok=True)
    flags = ("--release", "--build-name", info["build_name"], "--build-number", info["build_number"],
             f'--dart-define=HUARUNWIN_VERSION={info["app_version"]}',
             f'--dart-define=HUARUNWIN_UPDATE_CHANNEL={info["update_channel"]}')
    os.environ["FLUTTER_MACOS_ARM64_ONLY"] = "false"
    os.environ["FLUTTER_XCODE_ARCHS"] = "arm64" if architecture == "arm64" else "x86_64"
    os.environ["FLUTTER_XCODE_EXCLUDED_ARCHS"] = "x86_64" if architecture == "arm64" else "arm64"
    flutter("build", "macos", *flags)
    verify_documents(ROOT / "build/macos/Build/Products/Release/华润赢.app/Contents/Frameworks/"
                     "App.framework/Resources/flutter_assets")
    verify_tray(ROOT / "build/macos/Build/Products/Release/华润赢.app/Contents/Frameworks/"
                "App.framework/Resources/flutter_assets", "macos")
    run("bash", ROOT / "tool/ci/package_macos.sh",
        env={**os.environ, "ASSET_STEM": info["asset_stem"] + f"-macos-{architecture}",
             "MACOS_ARCH": architecture})


def package_linux(arm64=False):
    info = json.loads((ROOT / "build/release/metadata.json").read_text())
    OUTPUT.mkdir(parents=True, exist_ok=True)
    flags = ("--release", "--build-name", info["build_name"], "--build-number", info["build_number"],
             f'--dart-define=HUARUNWIN_VERSION={info["app_version"]}',
             f'--dart-define=HUARUNWIN_UPDATE_CHANNEL={info["update_channel"]}')
    if arm64:
        if os.environ.get("GITHUB_ACTIONS") == "true":
            raise ValueError("Linux ARM64 cross-builds are local only")
        toolchain = Path(os.environ["HUARUNWIN_ARM64_TOOLCHAIN"]).resolve(strict=True)
        sysroot = Path(os.environ["HUARUNWIN_ARM64_SYSROOT"]).resolve(strict=True)
        lib = sysroot / "usr/lib/aarch64-linux-gnu"
        if not (lib / "pkgconfig/gtk+-3.0.pc").is_file():
            raise ValueError("ARM64 sysroot must contain GTK development libraries")
        # Flutter's high-level build command selects the host architecture. The
        # generated CMake backend accepts the explicit linux-arm64 assemble target.
        flutter("build", "linux", "--config-only", "--no-pub", *flags)
        directory = ROOT / "build/linux/arm64/release"
        env = dict(os.environ, PKG_CONFIG_SYSROOT_DIR=str(sysroot), PKG_CONFIG_PATH="",
                   PKG_CONFIG_LIBDIR=f'{lib}/pkgconfig:{sysroot}/usr/share/pkgconfig')
        run("cmake", "-S", "linux", "-B", directory, "-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release",
            "-DFLUTTER_TARGET_PLATFORM=linux-arm64", f"-DCMAKE_TOOLCHAIN_FILE={toolchain}",
            f"-DCMAKE_EXE_LINKER_FLAGS=-Wl,-rpath-link,{lib}",
            f"-DCMAKE_SHARED_LINKER_FLAGS=-Wl,-rpath-link,{lib}", env=env)
        run("cmake", "--build", directory, "--target", "install", env=env)
    else:
        flutter("build", "linux", *flags)
        directory = ROOT / "build/linux/x64/release"
    verify_documents(directory / "bundle/data/flutter_assets")
    verify_tray(directory / "bundle/data/flutter_assets", "unix")
    run("bash", ROOT / "tool/ci/package_linux.sh", "arm64" if arm64 else "amd64",
        env={**os.environ, "ASSET_STEM": info["asset_stem"]})


def main():
    os.chdir(ROOT)
    command = sys.argv[1] if len(sys.argv) >= 2 else ""
    if command == "verify-documents" and len(sys.argv) == 3:
        verify_documents(sys.argv[2])
        verify_tray(sys.argv[2], "windows")
        return
    if command == "package" and len(sys.argv) == 3:
        package(sys.argv[2])
        return
    if command == "package-linux" and len(sys.argv) == 2:
        package_linux()
        return
    if sys.argv[1:] == ["package-linux", "--arm64"]:
        package_linux(arm64=True)
        return
    if len(sys.argv) != 2:
        raise ValueError("Usage: python tool/ci/build.py setup|deps|verify|package <arm64|amd64>|package-linux")
    if command == "setup":
        setup()
    elif command == "deps":
        flutter("pub", "get", "--enforce-lockfile")
    elif command == "verify":
        flutter("analyze")
        flutter("test")
    else:
        raise ValueError("Usage: python tool/ci/build.py setup|deps|verify|package <arm64|amd64>|package-linux")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        sys.exit(f"Build failed: {error}")
