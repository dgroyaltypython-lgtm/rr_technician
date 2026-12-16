# RR DigitalForge Technician — Android APK

Native Flutter Android app for the RR DigitalForge field-service workflow.

## What it does

- Scan the per-ticket technician QR issued by the RR DigitalForge CRM.
- Load the client, service request, address, priority and current job status from the existing CRM.
- Update a ticket to Pending, Processing or Complete; every update requires a reason.
- Ask for explicit GPS consent before requesting Android location permission.
- Send a first GPS point immediately, then update the existing CRM location endpoint every 15 seconds through a visible Android location foreground service.
- Show an ongoing notification while tracking is enabled, with a Stop sharing notification action and an in-app Stop button.
- Stop its foreground service when the ticket is completed, revoked or deleted (the backend responds 409/404 and the service stops on its next update).

## Backend required

This app connects to the same Flask + MongoDB CRM. Install the matching backend update from `RR_DigitalForge_CRM_MOBILE_API.zip` before building/testing this app. The matching backend adds `/api/field/<technician-token>/summary` for the mobile ticket detail view; the location/status endpoints already exist in the CRM.

The technician QR is a bearer credential. Anyone who has an unrevoked QR can open that ticket's technician portal and submit status/location updates. Regenerate the QR in the owner CRM if a QR is lost or exposed.

## Configure

1. Deploy the CRM behind a real HTTPS address reachable from the Android phone.
2. Start the app and scan the QR. When the QR contains a full HTTPS technician URL, the app automatically detects its server origin. Otherwise set the CRM HTTPS URL in Settings.
3. Verify the ticket details before starting location sharing.
4. Tick the consent checkbox and tap **Enable GPS & Start Sharing**. Accept Android location and notification permissions.
5. Keep the foreground service notification visible during the client visit. Tap **Stop sharing** in the app or notification when the visit ends.

Location updates are sent every 15 seconds while the foreground service is active. Android battery restrictions, revoked permission, disabled GPS, loss of mobile data, or a force-stop can interrupt updates. The app does not collect a route trail; the CRM stores only the latest location point and timestamp. The owner map treats the point as live only while the last update is recent.

## Build with Codemagic

This source bundle contains `codemagic.yaml`. Push the contents of this folder to its own Git repository, add that repository in Codemagic as a Flutter project, and start the workflow **RR DigitalForge rrdf_technician Android APK**. The workflow:

1. Uses Flutter 3.50.3 on Codemagic.
2. Generates the native Android project with `flutter create` so Gradle/AGP/Gradle Wrapper versions match that installed Flutter SDK.
3. Applies the Android camera and foreground-location permissions/service manifest.
4. Rewrites Flutter’s generated starter test with project-specific QR parsing tests, then runs `flutter pub get` and `flutter analyze`. This prevents the generic `material_ui` / `MyApp` test template from breaking analysis.
5. Builds `flutter build apk --release` and exposes the APK artifact.

No email recipient or signing credential is required for a test/sideload build. For Google Play distribution, configure your own Android upload keystore in Codemagic and adapt the build/signing workflow according to Codemagic's official signing guide.

For local generation of the Android folder, run `prepare_android.bat`, then:

```powershell
flutter pub get
flutter analyze
flutter build apk --release
```

## Requirements

- Flutter 3.50.3 / Dart 3.12 or newer (the Codemagic workflow pins Flutter 3.50.3).
- Android min SDK 24 in the generated Gradle project.
- CRM backend reachable via HTTPS from the technician phone.
- Camera and location permissions are used only for QR scanning and expressly enabled visit tracking.
