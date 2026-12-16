# StandPTrackIR

TrackIR head tracking for **Standard Procedures** (Godot 4.8). Player install
instructions: `packaging/INSTALL.txt` (also shipped in every release zip).

## How it works
- `override.cfg` beside the game exe registers `StandPTrackIR/trackir_loader.gd` as an autoload.
- The loader loads `sptrackir.dll` (a GDExtension built from `src/GodotExt`, which wraps `src/TrackingCore`) at runtime.
- Each frame, just before drawing, the head pose is added to the local player's camera via the
  RenderingServer. Off while dead, spectating, in Cinecam, or unfocused.

## Build
Requires Visual Studio (MSVC) and CMake.

```powershell
git clone --depth 1 --branch godot-4.4-stable https://github.com/godotengine/godot-cpp.git third_party/godot-cpp
cmake -S . -B build -G "Visual Studio 17 2022" -A x64
cmake --build build --config Release --target sptrackir
./scripts/package.ps1 -Version dev
```
(`build.cmd` does a Ninja build with a local VS install.)

## Releasing
Push a tag starting with `v` (e.g. `git tag v1.0.0 && git push --tags`). GitHub Actions builds
the DLL, packages `StandPTrackIR-<tag>.zip` and attaches it to a GitHub Release.
