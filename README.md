# Delear

Enter the size of a plot or flat, get ranked furnished layouts, review them in 2D and walk through them in 3D. Android, built with Flutter.

## Parts

| Path | What it does |
| --- | --- |
| `lib/core` | Layout generator, walls and doors, furniture placement, scores, hand edits. Plain Dart, no UI. `design.dart` holds every change an owner can make by hand. |
| `lib/data` | Saved designs, free allowance, Google Play plan, cloud backup |
| `lib/ui` | Screens and the 2D plan |
| `engine` | 3D viewer (three.js), bundled into `assets/engine` and shown offline in a WebView |
| `supabase` | Database tables and access rules for backup |

All plan lengths are in feet. The road is at the bottom of the drawing.

## Run

```
flutter run --flavor dev --dart-define-from-file=env/dev.json
```

`dev` and `prod` install side by side as separate apps, with separate data.

After changing anything in `engine/src`:

```
cd engine
npm install
npm run build
```

`npm run assets` downloads and compresses the models, materials and sky again. They come from [Poly Haven](https://polyhaven.com) and are CC0: free for commercial use, no credit required. Add names to rebuild only some, for example `npm run assets -- car stone`.

House fronts for each style are in `engine/src/facade.js`. Building and interior rates are in `lib/core/cost.dart`; review them once a year. The slanted pictures on the layout cards are drawn on the phone by the same 3D engine (`lib/ui/pictures.dart`) and kept in its cache. `assets/sample/home.json` is the plan drawn on the opening screen.

## Free or paid

Everything is free while `Access.charging` is off, and Google Play is not contacted. With it on, layouts stay free to generate and compare. Three properties open in full (3D, editing, PDF, saving) for free, each with all its layouts; after that a plan is needed. The number is `Access.freeHomes`. Purchases are checked with Google Play on the phone, not on a server.

Create two subscriptions in Play Console with these product IDs: `delear_pro_monthly` and `delear_pro_yearly`. Prices come from Play. Debug builds of `dev` have a button on the plan screen that unlocks everything.

## Cloud backup

Off until `env/dev.json` and `env/prod.json` hold a Supabase project URL and its publishable key (never the secret key). For each project:

1. Run `supabase/migrations/0001_designs.sql`.
2. In the sign-in email templates (Magic Link and Confirm signup), include `{{ .Token }}`, since the app asks for a code.
3. Set up an SMTP sender. The built-in one only sends a few emails an hour.

## Test

```
flutter analyze
flutter test
```

`flutter test` also writes sample plans to `build/fixtures`, which `node engine/serve.mjs` can serve to the viewer in a desktop browser.

## Release

1. Create an upload key and `android/key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. Never commit either; keep a backup.
2. `flutter build appbundle --flavor prod --release --dart-define-from-file=env/prod.json`

Without the key the release is left unsigned on purpose.

## Changing a design

`lib/ui/editor.dart` holds the plan being changed, the selection and undo. The 2D page and the 3D view both show it, with the same tools (`edit_panel.dart`). The 3D page only reports touches and drags; what they mean is decided in Dart, which sends the changed plan back.

Photos of furniture, tiles and paint (`capture_page.dart`, `lib/data/cutout.dart`) stay in the app's own folder on the phone and are not part of the backup. Google Play services download the model that cuts furniture out of its background the first time it is used; until then a simpler method is used.

## Fronts, ceilings, typed changes, CAD and VR

- Fronts are built in `engine/src/elevation.js` and named in `elevations` (`lib/core/models.dart`); ceilings are in `CEILINGS` (`engine/src/house.js`) and `ceilings`. A new one needs an entry on both sides.
- `lib/core/words.dart` understands typed changes in English and Hinglish from word lists, on the phone. `test/words_test.dart` prints what common requests do.
- `lib/core/dxf.dart` writes the plan as a DXF drawing in millimetres, one layer for each kind of part.
- In "Walk inside", the phone button turns the view with the phone. The headset button shows one picture for each eye; there is no correction for the lenses of a certain headset.

## Sharing a home

The share button of the 3D view offers pictures, a video, a PDF brochure (`buildBrochure`) and the whole 3D home as one web page (`lib/ui/shared_home.dart`): the viewer, the plan and every asset the plan uses, about 15 MB. It opens in any browser without internet. `test/share_test.dart` writes one to `build/shared-home.html`.
