# ClearLane Workspace Preferences

## Git & CI Workflow (Default)
- Never push directly to `main` unless the user explicitly asks.
- Once a batch of changes is complete and verified locally (`flutter analyze --no-fatal-infos` and `flutter test`), commit cleanly on a feature branch, push it to `origin` (`git push -u origin <branch>`), and open a Pull Request targeting `main` (`gh pr create --base main --head <branch> ...`) to trigger the GitHub Actions Android CI build (`ClearLane Android CI Build` in `.github/workflows/build.yml`).
- Report the PR URL and CI run status/link back to the user so they can review, download APK/AAB artifacts, and decide when to merge.
