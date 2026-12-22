# Allowing Accessibility

macOS lets an app move other apps' windows only after you allow it under Accessibility.

<img src="images/onboarding.png" width="640" alt="Ruta's welcome window: Let Ruta arrange your windows, with three illustrated steps and a heads-up about macOS's warnings">

The welcome window shows each step and warns, before you start, that macOS will show red
warnings about your data. It shows them for every app that arranges windows, because it has no
narrower permission to give.

**macOS 27.3 and later**

1. Open Ruta. Its welcome window shows the two steps below. If you closed it, choose **Allow
   Accessibility Access…** from the menu bar icon. Click **Open System Settings**. This opens
   Privacy & Security ▸ Accessibility, which macOS 27.3 titles **System & App Protection
   Override**. Ruta's window stays on top and moves beside System Settings, so the steps stay in
   view.
2. Click **+** under the list and choose **Ruta** in Applications. (A copy outside Applications
   isn't listed: its welcome window then offers **Copy Path**, for pasting into the file chooser's
   Go to Folder, ⇧⌘G.)
3. macOS asks you to **Choose Apps for "Ruta" to Control**. Click **Override System Protections**,
   the plain button on the left (macOS highlights **Choose Apps** instead), so Ruta can arrange
   every app's windows. A second sheet then lists everything the permission allows, and
   **Allow** stays off until you click OK on each item. It's broad because macOS can't limit
   Accessibility to window positions: the same API can read and operate any app's interface.
   Ruta uses it to read window positions, sizes and titles, and to move and resize windows,
   nothing else. It watches the left mouse button while Snap Areas is on, to see a window
   dragged to an edge, and never the keyboard. It only goes online when you check for
   updates. **Choose Apps** also works, but then Ruta skips the windows of every app you didn't
   pick.
4. Confirm with Touch ID or your password. Ruta notices right away and comes forward with "Ruta is
   ready" and a shortcut to try. You don't need to restart it. **Open System Settings** stays in
   that window, for when you want to change the permission later.
   **Open at login** is there too, and in Settings ▸ General.

<img src="images/onboarding-ready.png" width="420" alt="Ruta is ready: press Control-Option-W to arrange every window, an Open at login checkbox, and Open System Settings and Done buttons">

If your change in System Settings doesn't reach Ruta, the welcome window says so straight away,
instead of showing the same steps. That happens when you allow a different app, such as Ruta
when you're running Ruta Dev, or when an entry is left from a copy signed differently. It names
the app to look for, and suggests removing an existing entry with **−** before adding it again.

<img src="images/onboarding-missed.png" width="640" alt="Ruta Dev still isn't allowed: System Settings changed, but not for Ruta Dev. Check the name, then try again.">

Why the **+**: on 27.3 macOS shows its own permission prompt only to apps with Apple's
assistive-technology entitlement. Ruta doesn't have it, so it can't add itself to the list, and
you add it by hand.

**Before macOS 27.3**, clicking **Open System Settings** also adds Ruta to the Accessibility list,
and the welcome window shows one step: turn on the switch next to Ruta.

## If it doesn't work

Follow what macOS decided:

```sh
/usr/bin/log show --last 10m --info --predicate 'process == "universalAccessAuthWarn" AND eventMessage CONTAINS "event="'
/usr/bin/log stream --level info --predicate 'subsystem BEGINSWITH "com.curtisolson.Ruta"'
# Ruta logs "Accessibility access is now …", or "… settings changed, but Ruta's access is still …"
```

Ruta logs what happened (command outcomes, drag-to-snap drops, monitors starting) at info, and
why a window was skipped at debug. Add `--level debug` to the stream for those, or `--info
--debug` to `log show`.
