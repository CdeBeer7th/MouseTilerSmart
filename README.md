# Mouse Tiler Smart

A KWin script for KDE Plasma 6 that snaps windows with the mouse. Pause while dragging a window and a small popup opens next to the pointer. Move fast and it gets out of the way.

This is a modified version of [Mouse Tiler](https://github.com/rxappdev/MouseTiler) 7.0.1 by **rxappdev**, who wrote the script it is built on. If you find it useful, please support [the original author](https://buymeacoffee.com/rxappdev). Report problems with this version [here](https://github.com/CdeBeer7th/MouseTilerSmart/issues), not to the original project.

![The popup](assets/smart_popup.png)

## What is different from Mouse Tiler 7.0.1

* **Smart popup**: opens where you pause, hides on fast moves, and previews where the window will land.
* **Overlay areas**: pause in a cell to set one corner, sweep to the opposite corner and drop.
* **Snap assist**: after a window is snapped, other windows are offered for the space that is left, for 5 seconds by default. Click the cross or anywhere that is not a window to cancel. Also works with KWin's own edge and keyboard snapping.
* **Linked resizing**: windows snapped next to each other share their edge.
* **Layouts per screen**: give each monitor its own set.
* **Exact fractions**: thirds are real thirds, with even gaps.
* **Faster start, less memory**: layout lists are no longer copied on every read. In a test session, loading the configuration went from 736 ms to 5 ms.
* New defaults that work without setup, and settings for all of the above in the dialog.

The other Mouse Tiler features, such as auto tiling, custom layouts, virtual desktops and the toolbar, are still there. The toolbar is off by default.

## Install

1. Download `mousetiler-smart.kwinscript` from the [latest release](https://github.com/CdeBeer7th/MouseTilerSmart/releases/latest).
2. Open *System Settings > Window Management > KWin Scripts* and choose *Install from File...*
3. Turn off *Mouse Tiler* if you have it. The two use the same shortcuts and must not run together.
4. Turn on *Mouse Tiler Smart* and click *Apply*.

Or from a terminal: `kpackagetool6 --type=KWin/Script -i mousetiler-smart.kwinscript`

After an update, log out and in again: KWin keeps the old version loaded for the rest of the session.

## Settings

![The settings](assets/smart_settings.png)

Click the configure icon next to the script. To apply changes, turn the script off, click *Apply*, turn it on and click *Apply* again. This is a KDE limitation.

To keep your Mouse Tiler settings, copy the `[Script-mousetiler]` group in `~/.config/kwinrc` to `[Script-mousetiler-smart]` before you turn the script on.

If something goes wrong, turn the script off from a console:

```
kwriteconfig6 --file kwinrc --group Plugins --key mousetiler-smartEnabled false
qdbus-qt6 org.kde.KWin /KWin reconfigure
```

## Tested with

Fedora 45, KDE Plasma 6.8.4 on Wayland. Most testing was done in a nested KWin session with a scripted pointer. X11, touch and older Plasma versions are untested in this version.

## Development

`make build` creates the package. `python3 tests/check_config.py` checks that the settings dialog, the config schema and the defaults in the code agree.

## License

[GPL-3.0](LICENSE), the same as the original.
