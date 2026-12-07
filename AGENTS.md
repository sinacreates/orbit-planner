# Notes for AI coding assistants

- Swift Package, SwiftUI, macOS 14+. Code is in `Sources/Orbit/`. Build with `bash build.sh`; `Orbit.app` appears in the project folder.
- Building needs Apple Command Line Tools (`xcode-select --install`). Ask the user before installing anything.
- Never test on the user's real data. Set `ORBIT_DATA=<temp folder>`; add `--demo` to fill an empty one with samples.
- Logic test: `ORBIT_DATA=<temp folder> Orbit.app/Contents/MacOS/Orbit --demo --selftest-backup`, then read `/tmp/orbit_selftest.txt`.
- Screenshots: `ORBIT_DATA=<temp folder> Orbit.app/Contents/MacOS/Orbit --demo --snapshot <folder>`.
- If you change the data model, keep Backup and Restore working.
