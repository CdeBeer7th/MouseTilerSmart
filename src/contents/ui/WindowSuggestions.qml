import QtQuick
import org.kde.kwin
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

// Snap assist: after a window is snapped, a small picker appears in the space that is left
// and offers the other windows for a few seconds. It only covers its own card, so everything
// around it stays usable, and it goes away by itself.
PlasmaCore.Dialog {
    id: windowSuggestions

    property var activeScreen: null
    property var snappedWindow: null
    // Remaining free areas: {x, y, width, height, slot}. slot is the KWin quick tile to use, or ''
    property var targets: ([])
    property list<var> validWindows: ([])
    property bool placing: false

    property int suggestionsVisibility: 0
    property bool excludeOtherScreens: true
    property bool excludeOtherDesktops: true
    property bool excludeOtherActivities: true
    property bool excludeAutoTiled: true
    property bool excludeMinimized: true
    property int duration: 5000

    property int elapsed: 0
    property bool hovered: false
    property bool pointerMoved: false
    property var pointerStart: Qt.point(0, 0)

    readonly property int shadowMargin: 28
    readonly property int padding: 12
    readonly property int headerHeight: 30
    readonly property int cellWidth: 188
    readonly property int cellHeight: 142
    readonly property var target: targets.length > 0 ? targets[0] : ({x: 0, y: 0, width: 1, height: 1, slot: ''})
    readonly property int columns: Math.max(1, Math.min(validWindows.length, 3, Math.floor((target.width - padding * 2 - 24) / cellWidth)))
    readonly property int rows: Math.max(1, Math.min(Math.ceil(validWindows.length / columns), 2, Math.floor((target.height - headerHeight - padding * 2 - 24) / cellHeight)))
    readonly property int cardWidth: columns * cellWidth + padding * 2
    readonly property int cardHeight: rows * cellHeight + headerHeight + padding * 2

    width: cardWidth + shadowMargin * 2
    height: cardHeight + shadowMargin * 2
    x: Math.round(target.x + (target.width - width) / 2)
    y: Math.round(target.y + (target.height - height) / 2)
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus | Qt.BypassWindowManagerHint
    visible: false
    backgroundHints: PlasmaCore.Types.NoBackground
    location: PlasmaCore.Types.Desktop

    function init() {
        suggestionsVisibility = KWin.readConfig("suggestionsVisibility", 0);
        excludeOtherScreens = !KWin.readConfig("suggestOtherScreens", false);
        excludeOtherDesktops = !KWin.readConfig("suggestOtherDesktops", false);
        excludeOtherActivities = !KWin.readConfig("suggestOtherActivities", false);
        excludeAutoTiled = !KWin.readConfig("suggestAutoTiled", false);
        excludeMinimized = !KWin.readConfig("suggestMinimized", true);
        duration = Math.max(0.5, KWin.readConfig("snapAssistTime", 3.5)) * 1000;
    }

    function hide() {
        visible = false;
        targets = [];
        validWindows = [];
        snappedWindow = null;
    }

    function isOnCurrentDesktop(window) {
        return (window.onAllDesktops || window.desktops.includes(Workspace.currentDesktop))
            && (window.activities.length == 0 || window.activities.includes(Workspace.currentActivity));
    }

    function isVisibleSnapped(window) {
        return root.isValidWindow(window) && !window.minimized && isOnCurrentDesktop(window) && window.output.name == activeScreen.name
            && (window == snappedWindow || window.tile != null || root.isTiled(window));
    }

    function isOccupied(area) {
        return Workspace.stackingOrder.some((window) => {
            if (!isVisibleSnapped(window)) return false;
            let width = Math.min(area.x + area.width, window.x + window.width) - Math.max(area.x, window.x);
            let height = Math.min(area.y + area.height, window.y + window.height) - Math.max(area.y, window.y);
            return width > 0 && height > 0 && width * height > area.width * area.height * 0.5;
        });
    }

    // Space left on the screen next to a snapped area, nearest first
    function remainingAreas(rect, area, native) {
        let left = Math.abs(rect.x - area.x) < 3;
        let top = Math.abs(rect.y - area.y) < 3;
        let right = Math.abs(rect.x + rect.width - area.x - area.width) < 3;
        let bottom = Math.abs(rect.y + rect.height - area.y - area.height) < 3;
        let before = {x: area.x, y: area.y, width: rect.x - area.x, height: area.height, slot: native ? 'Left' : ''};
        let after = {x: rect.x + rect.width, y: area.y, width: area.x + area.width - rect.x - rect.width, height: area.height, slot: native ? 'Right' : ''};
        let above = {x: area.x, y: area.y, width: area.width, height: rect.y - area.y, slot: native ? 'Top' : ''};
        let below = {x: area.x, y: rect.y + rect.height, width: area.width, height: area.y + area.height - rect.y - rect.height, slot: native ? 'Bottom' : ''};
        let areas = [];

        if (top && bottom) {
            if (!left) areas.push(before);
            if (!right) areas.push(after);
        } else if (left && right) {
            if (!top) areas.push(above);
            if (!bottom) areas.push(below);
        } else if (left != right && top != bottom) {
            // A corner: first the rest of the same column, then the other side
            let rest = top ? below : above;
            areas.push({x: rect.x, y: rest.y, width: rect.width, height: rest.height, slot: native ? rest.slot + (left ? 'Left' : 'Right') : ''});
            areas.push(left ? after : before);
        }
        return areas;
    }

    function layoutAreas(tiles, tileIndex, area) {
        let convert = (tile) => {
            let width = tile.pxW == undefined ? tile.w / 100 * area.width : tile.pxW;
            let height = tile.pxH == undefined ? tile.h / 100 * area.height : tile.pxH;
            return {
                x: area.x + (tile.pxX == undefined ? tile.x / 100 * area.width : tile.pxX) - (tile.aX == undefined ? 0 : tile.aX * width / 100),
                y: area.y + (tile.pxY == undefined ? tile.y / 100 * area.height : tile.pxY) - (tile.aY == undefined ? 0 : tile.aY * height / 100),
                width: width,
                height: height,
                slot: ''
            };
        };
        let placed = convert(tiles[tileIndex]);
        // Leave out tiles that the placed window already covers
        return [...tiles].map(convert).filter((tile, index) => index != tileIndex
            && (Math.min(placed.x + placed.width, tile.x + tile.width) - Math.max(placed.x, tile.x) < 10
                || Math.min(placed.y + placed.height, tile.y + tile.height) - Math.max(placed.y, tile.y) < 10));
    }

    function updateValid() {
        let shown = [];
        let hidden = [];
        let order = [...Workspace.stackingOrder].reverse();

        for (let window of order) {
            if (window == snappedWindow || !root.isValidWindow(window) || window.fullScreen) continue;
            if (excludeAutoTiled && window.mt_auto) continue;
            if (excludeMinimized && window.minimized) continue;
            if (excludeOtherScreens && window.output.name != activeScreen.name) continue;
            if (excludeOtherDesktops && !window.onAllDesktops && !window.desktops.includes(Workspace.currentDesktop)) continue;
            if (excludeOtherActivities && window.activities.length > 0 && !window.activities.includes(Workspace.currentActivity)) continue;
            // Do not pull away windows that are already snapped next to this one
            if (isVisibleSnapped(window)) continue;
            if (window.minimized || !isOnCurrentDesktop(window)) {
                hidden.push(window);
            } else {
                shown.push(window);
            }
        }
        validWindows = [...shown, ...hidden];
    }

    function suggest(window, screen, areas) {
        hide();
        activeScreen = screen;
        snappedWindow = window;
        targets = areas.filter((area) => area.width >= 260 && area.height >= 220 && !isOccupied(area));
        updateValid();
        if (targets.length == 0 || validWindows.length == 0) {
            hide();
            return;
        }
        restartCountdown();
        visible = true;
    }

    function restartCountdown() {
        elapsed = 0;
        hovered = false;
        pointerMoved = false;
        pointerStart = Workspace.cursorPos;
    }

    function place(window) {
        let area = targets[0];
        let original = snappedWindow;
        placing = true;

        if (!window.onAllDesktops && !window.desktops.includes(Workspace.currentDesktop)) {
            window.desktops = [Workspace.currentDesktop];
        }
        if (window.activities.length > 0 && !window.activities.includes(Workspace.currentActivity)) {
            window.activities = [Workspace.currentActivity];
        }
        if (window.mt_auto) {
            autoTiler.disableAutoTiling(window);
        }
        if (window.minimized) {
            window.minimized = false;
        }
        if (window.maximizeMode > 0) {
            window.setMaximize(false, false);
        }
        if (area.slot) {
            if (window.output.name != activeScreen.name) {
                Workspace.sendClientToScreen(window, activeScreen);
            }
            Workspace.activeWindow = window;
            Workspace['slotWindowQuickTile' + area.slot]();
        } else {
            if (!window.mt_originalSize) {
                window.mt_originalSize = {x: window.x, y: window.y, width: window.width, height: window.height};
            }
            let geometry = {x: area.x, y: area.y, width: area.width, height: area.height};
            root.addMargins(geometry, true, true, true, true, Workspace.clientArea(KWin.FullScreenArea, activeScreen, Workspace.currentDesktop));
            root.tileWindow(window, geometry);
        }
        Workspace.raiseWindow(window);
        if (original && !original.deleted) {
            Workspace.activeWindow = original;
        }
        placing = false;

        let rest = targets.slice(1);
        let windows = [...validWindows].filter((w) => w != window);
        if (rest.length == 0 || windows.length == 0) {
            hide();
        } else {
            validWindows = windows;
            targets = rest;
            restartCountdown();
        }
    }

    function windowClosed(window) {
        if (!visible) return;
        if (window == snappedWindow) {
            hide();
            return;
        }
        let windows = [...validWindows].filter((w) => w != window);
        if (windows.length == 0) {
            hide();
        } else if (windows.length != validWindows.length) {
            validWindows = windows;
        }
    }

    Item {
        id: mainItem
        width: windowSuggestions.width
        height: windowSuggestions.height

        Colors {
            id: colors
        }

        // Outline of the area that a chosen window will fill. Never takes input.
        PlasmaCore.Dialog {
            property bool outputOnly: true

            x: windowSuggestions.target.x
            y: windowSuggestions.target.y
            width: windowSuggestions.target.width
            height: windowSuggestions.target.height
            visible: windowSuggestions.visible
            flags: Qt.BypassWindowManagerHint | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
            backgroundHints: PlasmaCore.Types.NoBackground
            location: PlasmaCore.Types.Desktop

            Item {
                width: windowSuggestions.target.width
                height: windowSuggestions.target.height

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 8
                    radius: 14
                    color: Qt.alpha(colors.accentColor, windowSuggestions.hovered ? 0.14 : 0.07)
                    border.color: Qt.alpha(colors.accentColor, windowSuggestions.hovered ? 0.9 : 0.5)
                    border.width: 2

                    Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                    Behavior on border.color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                }
            }
        }

        Timer {
            interval: 50
            repeat: true
            running: windowSuggestions.visible
            onTriggered: {
                if (root.moving || root.resizing) {
                    hide();
                    return;
                }
                let pos = Workspace.cursorPos;
                // A pointer that was simply left where the window was dropped does not count as hovering
                if (!pointerMoved && Math.hypot(pos.x - pointerStart.x, pos.y - pointerStart.y) > 8) {
                    pointerMoved = true;
                }
                let left = windowSuggestions.x + shadowMargin;
                let top = windowSuggestions.y + shadowMargin;
                let over = pointerMoved && pos.x >= left && pos.x <= left + cardWidth && pos.y >= top && pos.y <= top + cardHeight;
                if (hovered && !over) {
                    elapsed = Math.min(elapsed, duration / 2);
                }
                hovered = over;
                if (!hovered) {
                    elapsed += interval;
                    if (elapsed >= duration) {
                        hide();
                    }
                }
            }
        }

        Kirigami.ShadowedRectangle {
            id: card
            x: shadowMargin
            y: shadowMargin
            width: cardWidth
            height: cardHeight
            color: Qt.alpha(colors.surfaceColor, 0.96)
            border.color: colors.hairlineColor
            border.width: 1
            radius: 14
            shadow.size: 28
            shadow.yOffset: 6
            shadow.color: Qt.rgba(0, 0, 0, 0.45)

            Text {
                anchors.left: parent.left
                anchors.leftMargin: windowSuggestions.padding + 6
                anchors.right: closeButton.left
                y: windowSuggestions.padding
                height: headerHeight - 8
                verticalAlignment: Text.AlignVCenter
                text: cardWidth > 300 ? "Choose a window for this space" : "Place here"
                elide: Text.ElideRight
                color: colors.textColor
                font.family: Kirigami.Theme.defaultFont.family
                font.pixelSize: 13
                font.weight: Font.Medium
            }

            Rectangle {
                id: closeButton
                anchors.right: parent.right
                anchors.rightMargin: padding
                y: padding
                width: headerHeight - 8
                height: headerHeight - 8
                radius: height / 2
                color: closeHover.hovered ? colors.tileSiblingColor : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "✕"
                    color: colors.textColor
                    font.pixelSize: 11
                }
                HoverHandler { id: closeHover }
                TapHandler {
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    onTapped: hide()
                }
            }

            GridView {
                id: grid
                x: padding
                y: padding + headerHeight
                width: columns * cellWidth
                height: rows * cellHeight
                cellWidth: windowSuggestions.cellWidth
                cellHeight: windowSuggestions.cellHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: validWindows

                delegate: Item {
                    width: grid.cellWidth
                    height: grid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 9
                        color: itemHover.hovered ? Qt.alpha(colors.accentColor, 0.3) : colors.tileIdleColor
                        border.width: itemHover.hovered ? 2 : 1
                        border.color: itemHover.hovered ? colors.accentColor : colors.hairlineColor

                        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }

                        Item {
                            id: previewArea
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 8
                            height: parent.height - 42

                            readonly property real ratio: modelData.width / Math.max(1, modelData.height)

                            WindowThumbnail {
                                anchors.centerIn: parent
                                client: modelData
                                width: Math.min(parent.width, parent.height * previewArea.ratio)
                                height: Math.min(parent.height, parent.width / previewArea.ratio)
                            }
                        }

                        Kirigami.Icon {
                            id: windowIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 7
                            width: 18
                            height: 18
                            source: modelData.icon
                        }

                        Text {
                            anchors.left: windowIcon.right
                            anchors.leftMargin: 6
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: windowIcon.verticalCenter
                            text: modelData.caption
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: colors.textColor
                            font.family: Kirigami.Theme.defaultFont.family
                            font.pixelSize: 12
                        }

                        HoverHandler { id: itemHover }
                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: place(modelData)
                        }
                    }
                }
            }

            // Time left
            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: padding + 4
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5
                height: 3
                radius: 1.5
                width: (parent.width - padding * 2 - 8) * Math.max(0, 1 - elapsed / duration)
                color: colors.accentColor
                opacity: windowSuggestions.hovered ? 0.35 : 0.9
            }
        }
    }
}
