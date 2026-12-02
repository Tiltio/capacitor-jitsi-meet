## Example app

Minimal Capacitor 9 app to try the plugin on a device. Needs Node 24+.

### Run

From this folder:

```bash
npm install
npm run build
npx cap sync
npx cap run ios      # or: npx cap open ios
npx cap run android  # or: npx cap open android
```

On iOS, pick a development team in Xcode (Signing & Capabilities) before the first run.

### The plugin is installed as a copy

`.npmrc` sets `install-links=true`: `npm install` packs the plugin from `..` (only the files listed in its
`package.json` `files`, as published) and copies it into `node_modules`, instead of linking the repository.

Why: from Capacitor 9, `npx cap sync` rewrites every iOS plugin's `Package.swift` to point at the app's
`node_modules/@capacitor/ios`. With a link, it would rewrite the plugin's own `Package.swift` in this repository.

So, after changing the plugin (TypeScript or native code), refresh the copy:

```bash
npm run plugin
```

It builds the plugin, reinstalls it (a plain `npm install` keeps the old copy while the version is unchanged), builds
the app and runs `npx cap sync`.

Edit the plugin's native code in the repository (`../ios`, `../android`), not in Xcode or Android Studio through the
example app: they open the copy in `node_modules`, and `npm install` overwrites it.
