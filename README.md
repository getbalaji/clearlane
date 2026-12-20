# ClearLane: Arrow Jam Puzzle (Milestone 1 Starter)

100% ready for your **Primebook 2 Max** cloud-first workflow — zero local desktop SDKs required.

## 5-Minute Build & Play Steps (From Chrome on Primebook 2 Max)

1. **Create a new GitHub repository** named `clearlane` (private or public, empty — do not initialize with a README).
2. **Upload this unzipped folder's contents** into your `clearlane` repository:
   - Either click **uploading an existing file** on GitHub and drag all files/folders (`pubspec.yaml`, `memory.md`, `README.md`, `.github/`, `lib/`, `test/`), OR open **GitHub Codespaces** / **Firebase Studio** and upload `clearlane_milestone1.zip` then run `unzip clearlane_milestone1.zip && git add . && git commit -m "Milestone 1" && git push`.
3. **Watch GitHub Actions build your APK automatically:**
   - Open the **Actions** tab in your `clearlane` repo.
   - Click **ClearLane Android CI Build** (it starts automatically on push, or click **Run workflow**).
   - GitHub's free Linux runner will:
     - Generate the real native `android/` and `ios/` folders automatically (`com.balaji.clearlane`)
     - Run all **1,000-seed solvability tests** + **Level 1–5 ad-free tests**
     - Compile **`app-debug.apk`**
4. **Install & Play on your Primebook 2 Max & Android phone:**
   - Once the workflow shows a green check (~2–3 minutes), scroll down to **Artifacts** and click **`ClearLane-debug-apk`**.
   - Unzip the downloaded file and tap **`app-debug.apk`** on your Primebook 2 Max (or send it to your Android phone) to install and play!
