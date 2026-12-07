// Wallpaper picker, one of the island's panels (Island.qml, mode
// "wallpaper"), after the laptop island's WallpaperPicker: thumbnails of
// ~/Pictures/wallpapers with rounded corners, a faint outline, a white one
// and a white dot on the wallpaper in use, a little zoom under the finger,
// a placeholder while a thumbnail decodes. Tap one to set it
// (Status.setWallpaper; Wallpaper.qml draws it).
//
// For the phone: portrait thumbnails in two rows that scroll sideways, so
// the island's vertical drag (open / close) never fights the scrolling.
// The folder is watched: new files show up by themselves.
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell.Widgets

Item {
    id: picker

    property bool active: false     // set by the island: the panel is shown
    property real viewWidth: 500

    readonly property int rows: 2
    readonly property real thumbW: 112
    readonly property real thumbH: 224          // about the screen's shape
    readonly property real gap: 8

    implicitWidth: viewWidth
    // the grid fits as many rows as whole cells (gap included) fit
    implicitHeight: files.count > 0 ? rows * (thumbH + gap) : 120

    FolderListModel {
        id: files
        folder: "file://" + Status.wallDir
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.PNG", "*.JPG", "*.JPEG"]
        showDirs: false
        sortField: FolderListModel.Name
        caseSensitive: false
    }

    // on opening: back to the one in use
    onActiveChanged: if (active) revealTimer.restart()
    Timer {
        id: revealTimer
        interval: 60
        onTriggered: {
            for (let i = 0; i < files.count; i++)
                if (files.get(i, "fileName") === Status.wallpaper) {
                    grid.positionViewAtIndex(i, GridView.Center); return
                }
            grid.positionViewAtBeginning()
        }
    }

    // empty folder: say where the files go
    Text {
        visible: files.count === 0
        anchors.centerIn: parent
        width: parent.width - 20
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: "Pon imágenes en ~/Pictures/wallpapers"
        color: "#888888"
        font { family: Theme.barFont; pixelSize: 14 }
    }

    GridView {
        id: grid
        anchors.fill: parent
        visible: files.count > 0
        model: files
        flow: GridView.FlowTopToBottom          // columns of two, sideways
        flickableDirection: Flickable.HorizontalFlick
        cellWidth: picker.thumbW + picker.gap
        cellHeight: picker.thumbH + picker.gap
        clip: true
        cacheBuffer: 600

        delegate: Item {
            id: cell
            required property string fileName
            required property string filePath
            width: picker.thumbW
            height: picker.thumbH
            readonly property bool isActive: Status.wallpaper === fileName

            // ClippingRectangle: the image is cut to the rounded corners
            ClippingRectangle {
                anchors.fill: parent
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.10)
                border.width: cell.isActive ? 2 : 1
                border.color: cell.isActive ? "#ffffff"
                            : Qt.rgba(1, 1, 1, tap.pressed ? 0.67 : 0.13)
                Behavior on border.color { ColorAnimation { duration: 120 } }

                Image {
                    id: thumb
                    anchors.fill: parent
                    source: "file://" + cell.filePath
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    sourceSize.height: picker.thumbH * 2     // thumbnail size, x2 for the scale
                    Rectangle {         // placeholder while decoding
                        anchors.fill: parent
                        color: Qt.rgba(1, 1, 1, 0.08)
                        visible: thumb.status !== Image.Ready
                        Text {
                            anchors.centerIn: parent
                            text: "\u{F051F}"                // nf-md-timer_sand
                            color: Qt.rgba(1, 1, 1, 0.27)
                            font { family: Theme.barFont; pixelSize: 20 }
                        }
                    }
                }

                Rectangle {             // the one in use: a white dot
                    visible: cell.isActive
                    anchors { top: parent.top; right: parent.right; margins: 7 }
                    width: 9; height: 9; radius: 4.5
                    color: "#ffffff"
                }

                scale: tap.pressed ? 1.04 : 1.0
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
            }

            TapHandler {
                id: tap
                onTapped: Status.setWallpaper(cell.fileName)
            }
        }
    }
}
