import QtQuick
import org.kde.kwin
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

// Window {
PlasmaCore.Dialog {
    id: overlayTiler

    property var activeScreen: null
    property var clientArea: ({width: 1, height: 1, x: 0, y: 0})
    property var tilePadding: 2
    property int activeIndex: -1
    property int spanFromIndex: -1
    property real minSpanX: -1
    property real minSpanY: -1
    property real maxSpanX: -1
    property real maxSpanY: -1
    property var convertedOverlay: ([])
    property bool smartRevealed: false
    property bool movedSinceReveal: false
    property real revealX: 0
    property real revealY: 0
    property var selection: null
    readonly property bool revealed: root.config.tilerVisibility != 5 || smartRevealed

    // In smart mode the overlay appears on hold and then stays, since reaching a far tile needs fast moves
    function smartReveal() {
        if (smartRevealed) return;
        smartRevealed = true;
        let pos = root.getCursorPosition();
        revealX = pos.x;
        revealY = pos.y;
        movedSinceReveal = false;
        root.updateWindowVisibility();
    }

    // Pausing in a cell makes it the first corner of the area; moving on then stretches the area
    function smartRest(x, y) {
        if (!movedSinceReveal || spanFromIndex != -1 || activeIndex == -1) return;
        startSpanHere();
    }

    function startSpanHere() {
        spanFromIndex = activeIndex;
        updateSpan();
    }

    // Area that the window would fill, relative to the overlay, or null
    function updateSelection() {
        let geometry = getGeometry();
        if (geometry == null) {
            selection = null;
            return;
        }
        let preview = root.previewGeometry(geometry.x - clientArea.x, geometry.y - clientArea.y, geometry.width, geometry.height, clientArea);
        preview.x -= root.config.overlayScreenEdgeMargin;
        preview.y -= root.config.overlayScreenEdgeMargin;
        selection = preview;
    }

    onRevealedChanged: updateSelection()

    function smartHide() {
    }

    function smartDistance(x, y) {
        return 0;
    }

    // Workaround for plasma 6.6 and earlier - needed by Window and Plasma Dialog - replaced by Qt.WindowTransparentForInput in Plasma 6.7
    property bool outputOnly: true

    width: clientArea.width - root.config.overlayScreenEdgeMargin * 2
    height: clientArea.height - root.config.overlayScreenEdgeMargin * 2
    x: clientArea.x + root.config.overlayScreenEdgeMargin
    y: clientArea.y + root.config.overlayScreenEdgeMargin
    // flags: Qt.Popup | Qt.BypassWindowManagerHint | Qt.FramelessWindowHint
    // flags: Qt.Tool | Qt.BypassWindowManagerHint | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    flags: (root.config.displayAs == 0 ? 0 : Qt.Popup) | (Qt.BypassWindowManagerHint | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput)
    // color: "transparent" // Window
    visible: false
    backgroundHints: PlasmaCore.Types.NoBackground // PlasmaCore.Dialog
    // outputOnly: true // PlasmaCore.Dialog
    // type: PlasmaCore.Dialog.OnScreenDisplay
    location: PlasmaCore.Types.Desktop // PlasmaCore.Dialog

    function reset() {
        activeScreen = null;
        spanFromIndex = -1;
        activeIndex = -1;
        updateSpan();
    }

    function startAnimations() {
        overlayTiler.opacity = 0;
        showOverlayTilerAnimation.start();
    }

    function updateScreen() {
        if (activeScreen != Workspace.activeScreen) {
            autoTiler.updateShouldShowScreenEdges();
            root.logE('updateScreen ' + Workspace.virtualScreenSize);
            reset();
            activeScreen = Workspace.activeScreen;
            clientArea = Workspace.clientArea(KWin.FullScreenArea, activeScreen, Workspace.currentDesktop);
            convertLayoutToScreen();
        }
    }

    function convertLayoutToScreen() {
        let layout = root.config.overlay;
        let converted = [];
        for (let i = 0; i < layout.length; i++) {
            let tile = layout[i];
            let width = (tile.pxW == undefined ? tile.w / 100 * mainItem.width : tile.pxW);
            let height = (tile.pxH == undefined ? tile.h / 100 * mainItem.height : tile.pxH);
            converted.push({
                pxX: (tile.pxX == undefined ? tile.x / 100 * mainItem.width : tile.pxX) - (tile.aX == undefined ? 0 : tile.aX * width / 100),
                pxY: (tile.pxY == undefined ? tile.y / 100 * mainItem.height : tile.pxY) - (tile.aY == undefined ? 0 : tile.aY * height / 100),
                pxW: width,
                pxH: height
            });
        }
        convertedOverlay = converted;
    }

    function toggleSpan() {
        if (spanFromIndex != activeIndex && spanFromIndex == -1) {
            spanFromIndex = activeIndex;
            updateSpan();
        } else if (spanFromIndex >= 0) {
            spanFromIndex = -1;
            updateSpan();
        }
    }

    function updateSpan() {
        if (activeIndex == -1 || spanFromIndex == -1) {
            minSpanX = -1;
            minSpanY = -1;
            maxSpanX = -1;
            maxSpanY = -1;
        } else {
            let itemActive = tileRepeater.itemAt(activeIndex);
            let itemSpan = tileRepeater.itemAt(spanFromIndex);
            minSpanX = Math.min(itemActive.x, itemSpan.x);
            minSpanY = Math.min(itemActive.y, itemSpan.y);
            maxSpanX = Math.max(itemActive.x + itemActive.width, itemSpan.x + itemSpan.width);
            maxSpanY = Math.max(itemActive.y + itemActive.height, itemSpan.y + itemSpan.height);
        }
        updateSelection();
        root.log('Span activeIndex: ' + activeIndex + ' spanFromIndex: ' + spanFromIndex + ' minSpanX: ' + minSpanX + ' minSpanY: ' + minSpanY + ' maxSpanX: ' + maxSpanX + ' maxSpanY: ' + maxSpanY);
    }

    function getGeometry() {
        if (revealed && activeIndex >= 0) {
            let x, y, width, height;
            if (spanFromIndex >= 0) {
                x = clientArea.x + root.config.overlayScreenEdgeMargin + minSpanX;
                y = clientArea.y + root.config.overlayScreenEdgeMargin + minSpanY;
                width = maxSpanX - minSpanX;
                height = maxSpanY - minSpanY;
            } else {
                let item = tileRepeater.itemAt(activeIndex);
                x = clientArea.x + root.config.overlayScreenEdgeMargin + item.x;
                y = clientArea.y + root.config.overlayScreenEdgeMargin + item.y;
                width = item.width;
                height = item.height;
            }
            if (root.centerInTile) {
                return {
                    x: x + width / 2 - root.currentlyMovedWindow.width / 2,
                    y: y + height / 2 - root.currentlyMovedWindow.height / 2,
                    width: root.currentlyMovedWindow.width,
                    height: root.currentlyMovedWindow.height
                };
            } else {
                return {
                    x: x,
                    y: y,
                    width: width,
                    height: height
                };
            }
        }
        return null;
    }

    function getActiveVirtualDesktopIndex() {
        return -1;
    }

    function getActiveToolBarItemId() {
        return -1;
    }

    Item {
        id: mainItem
        width: overlayTiler.width
        height: overlayTiler.height
        visible: opacity > 0
        opacity: revealed ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic }
        }

        SequentialAnimation {
            id: showOverlayTilerAnimation
            running: false

            NumberAnimation {
                target: overlayTiler;
                property: "opacity";
                from: 0;
                to: 0;
                duration: 32;
            }

            NumberAnimation {
                target: overlayTiler;
                property: "opacity";
                from: 1;
                to: 1;
                duration: 1;
            }

            onFinished: {
                root.updateWindowVisibility();
            }
        }

        Colors {
            id: colors
        }

        Repeater {
            id: tileRepeater
            model: overlayTiler.convertedOverlay

            Item {
                id: tile

                property bool active: activeIndex == index
                property bool spanned: !active && Math.ceil(modelData.pxX) >= Math.floor(minSpanX) && Math.floor(modelData.pxX) + Math.floor(modelData.pxW) <= Math.ceil(maxSpanX) && Math.ceil(modelData.pxY) >= Math.floor(minSpanY) && Math.floor(modelData.pxY) + Math.floor(modelData.pxH) <= Math.ceil(maxSpanY)
                property bool spannedFrom: spanFromIndex == index

                x: modelData.pxX
                y: modelData.pxY
                width: modelData.pxW
                height: modelData.pxH

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    border.color: spannedFrom ? colors.accentColor : Qt.alpha(colors.textColor, 0.26)
                    border.width: spannedFrom ? 2 : 1
                    color: Qt.alpha(colors.surfaceColor, active || spanned ? 0.15 : 0.4)
                    radius: 12

                    Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
                    Behavior on border.color { ColorAnimation { duration: Kirigami.Units.shortDuration } }

                    Text {
                        anchors.centerIn: parent
                        color: colors.textColor
                        textFormat: Text.StyledText
                        text: {
                            let defaultHint = "";
                            let insertExtraBreak = false;

                            if (root.config.showHintHint) {
                                defaultHint += (defaultHint.length > 0 ? "<br>" : "") + "Configure tiler visibility and these hints in settings.";
                                insertExtraBreak = true;
                            }
                            if (root.config.hintShowAllSpan) {
                                if (insertExtraBreak) {
                                    defaultHint += "<br>";
                                    insertExtraBreak = false;
                                }
                                defaultHint += (defaultHint.length > 0 ? "<br>" : "") + (spannedFrom ? "Stop spanning (<b>" + root.config.shortcutShowAllSpan + "</b>)" : "Span from this tile (<b>" + root.config.shortcutShowAllSpan + "</b>)");
                                insertExtraBreak = true;
                            }
                            if (root.config.hintVisibility) {
                                if (insertExtraBreak) {
                                    defaultHint += "<br>";
                                    insertExtraBreak = false;
                                }
                                defaultHint += (defaultHint.length > 0 ? "<br>" : "") + "Toggle visibility (<b>" + root.config.shortcutVisibility + "</b>)";
                            }
                            if (root.config.hintInputType) {
                                if (insertExtraBreak) {
                                    defaultHint += "<br>";
                                    insertExtraBreak = false;
                                }
                                defaultHint += (defaultHint.length > 0 ? "<br>" : "") + "Input type: " + (root.useMouseCursor ? "Mouse" : "Window") + " (<b>" + root.config.shortcutInputType + "</b>)";
                            }
                            if (root.config.hintCenterInTile) {
                                if (insertExtraBreak) {
                                    defaultHint += "<br>";
                                    insertExtraBreak = false;
                                }
                                defaultHint += (defaultHint.length > 0 ? "<br>" : "") + "Center in tile: " + (root.centerInTile ? "Enabled" : "Disabled") + " (<b>" + root.config.shortcutCenterInTile + "</b>)";
                            }
                            if (root.config.hintChangeMode) {
                                insertExtraBreak = false;
                                defaultHint += (defaultHint.length > 0 ? "<br><br>" : "") + "Switch mode (<b>" + root.config.shortcutChangeMode + "</b>)";
                            }

                            if (root.centerInTile) {
                                return (spannedFrom ? "<b>Center in spanned tiles</b><br><br>" : "<b>Center in this tile</b><br><br>") + defaultHint;
                            } else {
                                return defaultHint;
                            }
                            return defaultHint;
                        }
                        font.pixelSize: 16
                        font.family: "Noto Sans"
                        horizontalAlignment: Text.AlignHCenter
                        visible: root.config.showOverlayTextHint && (active && spanFromIndex == -1 || spannedFrom)
                    }
                }
            }
        }

        Rectangle {
            id: selectionRect

            property bool animate: false

            // Keep the last geometry while fading out
            property var target: ({x: 0, y: 0, width: 0, height: 0})
            Connections {
                target: overlayTiler
                function onSelectionChanged() {
                    if (selection != null) selectionRect.target = selection;
                }
            }

            x: target.x
            y: target.y
            width: target.width
            height: target.height
            radius: 14
            color: Qt.alpha(colors.accentColor, 0.28)
            border.color: colors.accentColor
            border.width: 2
            opacity: selection != null ? 1 : 0
            visible: opacity > 0
            onOpacityChanged: animate = opacity > 0.5

            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
            Behavior on x { enabled: selectionRect.animate; NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: selectionRect.animate; NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
            Behavior on width { enabled: selectionRect.animate; NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }
            Behavior on height { enabled: selectionRect.animate; NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic } }

            Rectangle {
                anchors.centerIn: parent
                width: selectionText.implicitWidth + 24
                height: selectionText.implicitHeight + 12
                radius: height / 2
                color: Qt.alpha(colors.surfaceColor, 0.94)
                border.color: colors.hairlineColor
                border.width: 1

                Text {
                    id: selectionText
                    anchors.centerIn: parent
                    text: Math.round(selectionRect.target.width) + " × " + Math.round(selectionRect.target.height)
                    color: colors.textColor
                    font.family: Kirigami.Theme.defaultFont.family
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }
            }
        }

        Rectangle {
            id: popupWindowCursor
            anchors.left: parent.left
            anchors.leftMargin: root.getCursorPosition().x - clientArea.x - 6
            anchors.top: parent.top
            anchors.topMargin: root.getCursorPosition().y - clientArea.y - 6
            width: 12
            height: 12
            border.color: colors.tileBorderColor
            border.width: 2
            color: colors.tileBackgroundColorActive
            radius: 6
            visible: !root.useMouseCursor

            Rectangle {
                anchors.centerIn: parent
                width: 2
                height: 2
                color: colors.textColor
                radius: 1
                opacity: 0.8
            }
        }

        Timer {
            interval: root.config.overlayPollingRate
            repeat: true
            running: overlayTiler.visible
            onTriggered: {
                updateScreen();

                if (Math.hypot(root.getCursorPosition().x - revealX, root.getCursorPosition().y - revealY) > 24) {
                    movedSinceReveal = true;
                }

                let localCursorPos = Workspace.activeScreen.mapFromGlobal(root.getCursorPosition());
                let x = localCursorPos.x - root.config.overlayScreenEdgeMargin;
                let y = localCursorPos.y - root.config.overlayScreenEdgeMargin;
                let index = -1;

                for (let i = 0; i < tileRepeater.count; i++) {
                    let item = tileRepeater.itemAt(i);
                    if (item.x <= x && item.x + item.width >= x && item.y <= y && item.y + item.height >= y) {
                        index = i;
                        break;
                    }
                }

                if (index != activeIndex) {
                    activeIndex = index;
                    updateSpan();
                }
            }
        }
    }
}