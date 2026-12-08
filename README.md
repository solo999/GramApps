# GramCalc and GramCurrency

A calculator (`com.grammon.calc`) and a currency converter (`com.grammon.currency`) for Mac, each with an
interactive WidgetKit widget. Published on the Mac App Store by Eleese Ltd (team `24H9DWRHLY`).

- `Shared/`: the calculator engine, the converter, rates and the shared UI. It is used by all four targets, so the
  two apps can later become one app with a single `WidgetBundle`.
- `CalcApp/`, `CalcWidget/`, `CurrencyApp/`, `CurrencyWidget/`: the apps and their widget extensions.
- `Tools/gen-project.py`: generates `WidgetCalc.xcodeproj`. Bump `CURRENT_PROJECT_VERSION` there for each upload.
- `Tools/make-icons.sh`: builds the light/dark app icons (`AppIcon.icon`).
- `AppStore/`: store texts (`metadata.json`, en-US and ru), screenshots and export options.
- `Tools/asc-setup.mjs <bundleId> [--build]`: fills the App Store Connect listing through the API.
  It needs `~/.config/grammon/appstore-connect.env` and an untracked `AppStore/review-contact.json`.
- `Tools/upload.sh <Name> <archive>`: uploads an archive to App Store Connect.
- `docs/`: the support page and privacy policy, served by GitHub Pages at
  https://solo999.github.io/GramApps/.
