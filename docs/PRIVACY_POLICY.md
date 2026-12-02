# Privacy Policy for Knurlo (Pocket Utility Studio)

**Last Updated:** December 2, 2026  
**Package Name:** `com.technorchid.knurlo`

Knurlo ("the App") is an on-device Android utility and focus control application. Your privacy is fundamental to the design of Knurlo.

## 1. Data Collection & Sharing
- **Zero Data Collected or Transmitted:** Knurlo operates 100% offline on your device. It has no user accounts, no cloud backend, no analytics SDKs, no crash-reporting uploads, and no advertising networks.
- **Local Storage Only:** Your app profiles, blocked package/website rules, schedules, focus timer statistics, action history, and diagnostic error logs remain solely in private Android app storage (`SharedPreferences`). You can delete Action History or Diagnostic Logs at any time from Settings.

## 2. Sensitive Permissions & How They Are Used On-Device

### Android AccessibilityService (`BIND_ACCESSIBILITY_SERVICE`)
With your explicit consent via our in-app prominent disclosure dialog, AccessibilityService is used exclusively on-device to:
1. Execute user-triggered virtual hardware actions (`Lock Screen`, `Power Menu`, `Screenshot`).
2. Identify active foreground app package transitions to apply per-app floating console profiles and **automatically hide overlays over banking and UPI payment apps** (Payment Shield).
3. Enforce user-configured **App Blocker**, **Website Blocker** (reading only the browser address bar domain when Website Blocker is enabled), and **Short-Video Guard** limits.

Knurlo **never** reads keystrokes, passwords, notifications, personal messages, payment credentials, or screen contents of banking/payment applications, and never records accessibility events externally.

### Display Over Other Apps (`SYSTEM_ALERT_WINDOW`)
Used to display the user-positioned floating hardware control capsule, expandable key pad, cross-app Keep Screen Awake window, and low-light Extra Dim comfort filter.

### Usage Access (`PACKAGE_USAGE_STATS`)
Used locally when granted to summarize daily and 7-day app usage duration and device unlock counts in the Digital Wellbeing tab.

### Installed App List (`QUERY_ALL_PACKAGES` / Launcher Queries)
Used strictly locally to let you select apps inside **App Profiles**, **App Blocker**, and **Payment Shield**. This list never leaves your phone.

### Device Administrator (`BIND_DEVICE_ADMIN`, Optional)
Only active if you manually enable **Strict Focus Lock** uninstall protection. Prevents removing Knurlo during an active focus lock timer and unlocks automatically once the countdown expires.

## 3. Backups & Data Control
- When you use **Export JSON**, Knurlo writes settings to a file location you explicitly pick via Android's Storage Access Framework.
- **Diagnostic Reports** generated inside the Device Reliability Centre contain only service health states, Android OS/manufacturer metadata, and recent local error categories — no personal identifiers or usage history.

## 4. Children's Privacy
Knurlo does not knowingly collect personal information from anyone, including children under 13.

## 5. Contact
For privacy questions or support, please contact the developer via the support email listed on Knurlo's Google Play Store listing or GitHub repository (`https://github.com/Subrata0Ghosh/tools_app`).
