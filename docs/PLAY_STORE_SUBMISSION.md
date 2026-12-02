# Knurlo — Google Play Store Publishing Guide & Checklist

## 1. Signed Release Bundle (`.aab`) & Upload Keystore
- Play Console requires a signed Android App Bundle:
  `build/app/outputs/bundle/release/app-release.aab`
- Upload signing config is wired in `android/app/build.gradle.kts` via `android/key.properties` (gitignored).
- **IMPORTANT:** Back up `android/app/knurlo-upload-key.jks` and `android/key.properties` securely outside this repo (e.g., encrypted password manager / private drive). Losing your upload key requires a Play App Signing key reset request.
- R8 minification + resource shrinking (`isMinifyEnabled = true`, `isShrinkResources = true`) and `android/app/proguard-rules.pro` are enabled for lean Play Store downloads.

## 2. Store Listing Copy
- **App Name (<=30 chars):** `Knurlo` (or `Knurlo: Pocket Utility Studio`)
- **Short Description (<=80 chars):**
  `Floating hardware keys, per-app controls, focus blocker & UPI payment privacy.` *(78 chars)*
- **Category:** Productivity (or Tools)
- **Developer Contact Email:** `technorchid.dev@gmail.com`
- **Full Description Draft:**
  > Knurlo is a private, 100% on-device personal Android control system designed like a physical pocket utility instrument.
  >
  > **Context-Aware Floating Console & Virtual Keys**
  > - Floating Lock Screen, Power Menu, Volume controls, Screenshot, Flashlight, Extra Dim & Keep Screen Awake.
  > - Custom per-app floating console profiles with drag-and-drop key ordering, opacity, and visibility rules (Video, Navigation, Reading, Gaming, Custom).
  >
  > **Payment Shield (UPI & Banking Privacy)**
  > - Automatically hides floating overlays whenever banking or UPI payment apps are opened and restores them cleanly afterwards.
  >
  > **Focus Timer, App/Site Blocker & Short-Video Guard**
  > - Block specific distracting websites inside browsers without blocking your entire browser.
  > - Limit or block Shorts & Reels independently from long-form videos.
  > - Scheduled app blocking and optional timed Strict Focus Lock.
  >
  > **Device Reliability & Action History**
  > - Live permission & scheduler self-check centre with OEM battery tips (Samsung, Xiaomi, OnePlus, OPPO, Vivo, Realme, Motorola).
  > - Reversible Smart Modes with compare-and-restore that preserves manual edits.
  >
  > **100% On-Device Privacy**
  > No accounts, no tracking SDKs, no cloud uploads.

## 3. Graphic Assets Needed in Play Console
- **App Icon:** 512 x 512 px PNG (exported from adaptive launcher artwork)
- **Feature Graphic:** 1024 x 500 px PNG/JPG
- **Phone Screenshots:** Minimum 2–4 vertical screenshots (e.g., Home Studio, App Profiles Editor, Control Console, Device Reliability / Focus Timer).

## 4. App Content & Policy Declarations (Play Console)

### A. Privacy Policy URL
Host `docs/PRIVACY_POLICY.md` publicly (e.g., GitHub Pages or public raw GitHub link: `https://raw.githubusercontent.com/Subrata0Ghosh/tools_app/master/docs/PRIVACY_POLICY.md`) and paste that URL in **App content -> Privacy policy** and **Data safety**.

### B. Data Safety Questionnaire
- **Does your app collect or share any of the required user data types?** -> **No** (All preferences, focus metrics, usage stats summaries, and error logs remain locally on-device and are never transmitted).

### C. Accessibility API Declaration (Required)
Google Play reviews `BIND_ACCESSIBILITY_SERVICE` strictly:
1. **Prominent Disclosure in App:** Already shown before Android Accessibility Settings opens in both `OnboardingScreen` and `PermissionCentreScreen`.
2. **Core Functionality Explanation:** Provide a concise explanation that AccessibilityService powers global hardware-button replacements (Lock Screen, Power Menu, Screenshot), context-aware overlay switching / Payment Shield auto-hiding over UPI apps, and user-configured Focus/Short-Video blocking — with zero remote data collection.
3. **Unlisted YouTube Demonstration Video (Mandatory):** Record a ~45s screen recording on a real device/emulator showing:
   - The in-app Accessibility prominent disclosure modal and tapping "I Agree & Open Settings".
   - Enabling Knurlo Accessibility Service in Android Settings.
   - Using virtual Lock/Power/Screenshot or App Profiles/Shorts Blocker from the floating pill, plus Payment Shield hiding overlays automatically.

### D. Other App Content Forms
- **Usage Access (`PACKAGE_USAGE_STATS`):** Used solely to display local daily/7-day digital wellbeing stats.
- **Foreground Service (`specialUse`):** Already declared with `PROPERTY_SPECIAL_USE_FGS_SUBTYPE`. Provide demo video showing persistent floating pill / Quick Controls notification bar when enabled by user.
- **Device Admin (`BIND_DEVICE_ADMIN`):** Optional uninstall protection only when user activates timed Strict Focus Lock.
- **Ads:** No, app contains no ads.
- **Target Audience:** Ages 13+ / General (not targeting young children).
