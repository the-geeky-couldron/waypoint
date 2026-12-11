# Android Auto

The phone's **Adaptive name size** setting also applies to the projected map. It scales map labels according to the projected surface's dimensions and density; the slider controls the strength and is saved on the device. Enlarged road names can overlap to reduce omissions, and some may still be hidden on short streets. Turning the setting off restores each world's original label sizes and collision rules. The selected route also uses a zoom-dependent stroke width and contrasting casing on Android Auto across all worlds, independently of this setting.

Waypoint projects the phone's selected world and navigation session to the Android Auto screen. Search, saved places, route preview, map movement, recentering, zoom, distance units and voice settings use host-safe car templates. Selecting another world on the phone changes the car map without ending the route.

## Enable Waypoint

1. Open **Android Auto** in phone settings and select **Customize launcher**.
2. Enable **Waypoint** if it is listed.
3. Reconnect the phone, choose Waypoint in the car launcher and grant precise location on the phone if prompted.

## If Waypoint is missing

A plain GitHub-sideloaded APK works on a phone yet stays absent from the car launcher and **Customize launcher**. Android's **Unknown sources** setting does not make an ineligible Car App Library app appear. The maintainer has not configured a Google Play Internal App Sharing or internal testing track for this project. Do not treat a plain APK reinstall or relaxed host certificate check as a fix.

### Unofficial sideload setup (KingInstaller + Shizuku)

On stock Android phones without Google Play distribution, [KingInstaller](https://github.com/fcaronte/KingInstaller) can install `Waypoint.apk` with Play Store install attribution (`Installed by: com.android.vending` and `Requested by: com.google.android.packageinstaller`):

1. Uninstall any plain-sideloaded Waypoint first so Android writes a fresh install record.
2. Try KingInstaller's **Classic** mode on Android 10–13; on **Pixel / Android 14–17** and most modern OEMs (Samsung, Honor, Realme, Xiaomi/POCO/Redmi, OnePlus/OPPO), install and start **Shizuku** (or **Shizuku-Next**) via **Wireless debugging** and switch KingInstaller to **Shizuku** mode (**Shizuku Trick**).
   - **Xiaomi / POCO / Redmi:** also enable **Install via USB** and **USB debugging (Security settings)** in Developer options.
   - **OnePlus / OPPO / Realme:** enable **Disable permission monitoring** in Developer options.
   - **Rooted devices (fallback):** enable **Root Trick** if vendor restrictions block Shizuku.
3. Force-stop **Android Auto**, open **Android Auto → Customize launcher**, and enable **Waypoint**.
4. Install future updates through **KingInstaller** as well—using Waypoint's built-in GitHub updater resets the install record and hides Waypoint from Android Auto again.

This is a third-party user-side workaround and is not guaranteed across future Android Auto updates.

The Desktop Head Unit (DHU) is the local development test path. A successful DHU session does not prove real-car distribution eligibility. Follow the [Android Auto setup and testing guide](https://github.com/the-geeky-couldron/waypoint/blob/dev/docs/guide.md#android-auto) and [maintainer checklist](https://github.com/the-geeky-couldron/waypoint/blob/dev/docs/releasing.md#android-auto-distribution-and-testing).

## Shared destination behavior

An incoming destination goes through a confirmation flow. Waypoint does not silently replace an active destination. Opening car menus does not end the connected session; disconnecting the head unit leaves phone guidance running.
