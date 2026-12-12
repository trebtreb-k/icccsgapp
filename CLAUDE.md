# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

ICC CSG "Sales Tools" mobile app (bundle id `th.co.icc.salestools`): Ionic 5 + Angular 11 + **Cordova** (not Capacitor), targeting Android and iOS. Requires Node 20, `@ionic/cli`, and `cordova@12` installed globally.

## Branches

`main` and `ios` are maintained separately and are **not** merged:
- `main` — Android builds.
- `ios` — iOS/App Store builds (Firebase 10, privacy manifest, iOS 13 target, iOS safe-area and InAppBrowser 6 fixes).

Changes to shared app code (`src/`) are made on `main` first, then cherry-picked to `ios`. After switching branches, re-run `npm install`, `npx patch-package`, and `cordova prepare`, because the plugins differ.

## Commands

```bash
npm install
ionic serve                              # browser dev server (native plugins unavailable)
ionic build && ionic cordova prepare     # web build + sync into platforms/
ionic cordova build android --prod
ionic cordova build ios --prod
npm run lint                             # ng lint (angular-eslint)
npm test                                 # ng test (Karma + Jasmine, Chrome)
```

Use Node 20 (`nvm use 20`); the Angular 11 toolchain doesn't work on newer Node.

### iOS simulator
`cordova run/build ios --emulator` picks a hard-coded iPhone SE that may not exist for the installed runtimes, so build with xcodebuild directly:
```bash
npx ng build && npx cordova prepare ios && node scripts/before_compile_ios.js
cd platforms/ios && xcodebuild -workspace "ICCCSG APP.xcworkspace" -scheme "ICCCSG APP" \
  -configuration Debug -sdk iphonesimulator -destination "id=<simulator-udid>" SYMROOT="$PWD/build" build
xcrun simctl install booted "build/Debug-iphonesimulator/ICCCSG APP.app" && xcrun simctl launch booted th.co.icc.salestools
```

Run a single spec by temporarily changing `describe`/`it` to `fdescribe`/`fit`, or by narrowing the context regex in `src/test.ts`. Most `*.spec.ts` files are untouched CLI scaffolds.

## Versioning / release

When bumping the version, update all three together:
- `config.xml` → `<widget version="...">`
- `src/environments/environment.prod.ts` → `version`
- `src/environments/environment.ts` → `version: 'debug.<x.y.z>'`

## Native build quirks

- `platforms/`, `plugins/`, and `www/` are gitignored and regenerated; never put fixes there. Persist native fixes via:
  - `patches/` (patch-package) for `cordova-plugin-fcm-with-dependecy-updated`, `com-sarriaroman-photoviewer`, `ion2-calendar`. Note `postinstall` in `package.json` sits at the top level, **not** inside `scripts`, so it does not run automatically — apply patches with `npx patch-package` after `npm install`.
  - `scripts/before_compile_android.js` / `before_compile_ios.js` — Cordova `before_compile` hooks (registered in `config.xml`) that rewrite generated Gradle files / AndroidManifest / Info.plist / iOS deployment target in `platforms/`.
  - `config.xml` (SDK levels: min 24 / target 36, `edit-config` permission strings, plugin variables) and the `cordova.plugins` block in `package.json`.
- iOS deployment target is 13.0, set in two places that must match: `deployment-target` in `config.xml` (drives the Podfile) and `newVersion` in `scripts/before_compile_ios.js`.
- iOS Firebase is 10.x (`IOS_FIREBASE_MESSAGING_VERSION`), which needs privacy manifests for App Store upload. The FCM patch replaces the removed `FIRInstanceID` API and adds `use_frameworks!`; without the patch applied, iOS won't build.
- The app's own iOS privacy manifest (required-reason APIs) lives in `<privacy-manifest>` in `config.xml`; update it when adding native plugins.
- iOS draws edge-to-edge under the status bar, so `--ion-safe-area-*` must only be zeroed for Android (`html.plt-android` in `src/theme/variables.scss`).
- Android targets SDK 36: plugins requesting legacy `READ/WRITE_EXTERNAL_STORAGE` are silently denied, which is why PhotoViewer was patched.
- Firebase config: `google-services.json` and `GoogleService-Info.plist` at the repo root.

## Architecture

- **Backend endpoints** live in `src/app/services/api/api.root.ts`. Each backend is a `RootServer` (production/development host + port); `current()` in `api.config.ts` picks one based on `environment.production`. Exported maps: `ST_ROOT` (Sales Tools microservices on `salestoolsapi.icc.co.th`, one port per domain: authen 7111, csg-plan 7113, customer 7114, income 7116, workflow 7117, …), `HH_ROOT` (HisHer), `FB_ROOT` (OTP). **Both environment files set `production: true`**, so `ionic serve` also hits production APIs; switch to `webapidev.icc.co.th` by flipping that flag.
- **API services**: one folder per domain under `services/api/<domain>/`, each a thin `HttpClient` wrapper returning `.toPromise()`; pages `await` them. No HTTP interceptor — auth headers (`Bearer` token) are set manually where needed.
- **Auth flow**: `AuthenService.authenticationState` (BehaviorSubject: `unknown` | `authorized` | `unauthorized`) is the single source of truth, read synchronously by `AuthenGuard`. `AppComponent` boots by reading `USER_TOKEN` / `USER_INFO` from Ionic Storage (`StorageService`), re-verifying the token, then routes `EMPLOYEE` users to `/home` and other user types (guests/customers) to `/guest-home` (guest-* pages). Profile pictures for employees come from MinIO (`ST_USER_PICTURE`).
- **Pages**: every page under `src/app/pages/` is a lazy-loaded Angular module registered in `app-routing.module.ts`; only `home` is guarded. Home menus navigate via a per-menu `redirect` value (may be undefined — guard against it).
- **Native features** are used through `@ionic-native/*` wrappers: FCM push (`services/fcm`), barcode/QR scanning for check-in/out, camera + crop + upload (`services/upload-images`), geolocation, fingerprint, PhotoViewer. Always handle the user-cancel path of scanners/pickers so loading overlays (`services/utils/loading`) are dismissed.
- Shared utilities: `services/utils/{alert,loading,lodash,moment}`; `services/crypto` wraps CryptoJS AES.

## Conventions

- ESLint (`.eslintrc.json`): component classes end in `Page` or `Component`, selectors use `app-` prefix, kebab-case. Prettier config in `.prettierrc.json`.
- UI text and code comments are often in Thai.
