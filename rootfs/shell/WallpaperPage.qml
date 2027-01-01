// One page of the island's wallpaper picker (Island.qml): up to `perPage`
// thumbnails of ~/Pictures/wallpapers, from `start`, in a 4 x 2 grid. The
// island swipes between pages, so the thumbnails themselves never scroll
// (a scroll of their own would fight the page swipe).
// After the laptop island's WallpaperPicker: rounded thumbnails, a faint
// outline, a white outline and a white dot on the wallpaper in use, a
// little zoom under the finger, a placeholder while decoding. Tap one to
// set it (Status.setWallpaper; Wallpaper.qml draws it).
import QtQuick
import Quickshell.Widgets

Item {
    id: page

    required property var files     // FolderListModel of ~/Pictures/wallpapers
    property int start: 0
    property real viewWidth: 500

    readonly property int perPage: 8
    readonly property int columns: 4
    readonly property real gap: 8
    readonly property real thumbW: Math.floor((viewWidth - gap * (columns - 1)) / columns)
    readonly property real thumbH: Math.round(thumbW * 1.9)     // about the screen's shape
    readonly property int count: Math.max(0, Math.min(perPage, files.count - start))

    implicitWidth: viewWidth
    implicitHeight: files.count === 0 ? 90 : 2 * thumbH + gap

    // empty folder: say where the files go
    Text {
        visible: page.files.count === 0
        anchors.centerIn: parent
        width: parent.width - 20
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: "Pon imágenes en ~/Pictures/wallpapers"
        color: Theme.qsMuted
        font { family: Theme.barFont; pixelSize: 14 }
    }

    Grid {
        columns: page.columns
        spacing: page.gap
        Repeater {
            model: page.count
            Item {
                id: cell
                required property int index
                readonly property string fileName: page.files.get(page.start + index, "fileName") || ""
                readonly property string filePath: page.files.get(page.start + index, "filePath") || ""
                readonly property bool isActive: fileName !== "" && Status.wallpaper === fileName
                width: page.thumbW
                height: page.thumbH

                // ClippingRectangle: the image is cut to the rounded corners
                ClippingRectangle {
                    anchors.fill: parent
                    radius: Theme.r(12)
                    color: Qt.rgba(1, 1, 1, 0.10)
                    border.width: Theme.neo ? (cell.isActive ? 6 : 3) : cell.isActive ? 2 : 1
                    border.color: Theme.neo ? (cell.isActive ? Theme.neoOrange : Theme.ink)
                                : cell.isActive ? "#ffffff"
                                : Qt.rgba(1, 1, 1, tap.pressed ? 0.67 : 0.13)
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    Image {
                        id: thumb
                        anchors.fill: parent
                        source: cell.filePath === "" ? "" : "file://" + cell.filePath
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        smooth: true
                        sourceSize.height: page.thumbH * 2      // thumbnail size, x2 for the scale
                        Rectangle {         // placeholder while decoding
                            anchors.fill: parent
                            color: Qt.rgba(1, 1, 1, 0.08)
                            visible: thumb.status !== Image.Ready
                            Text {
                                anchors.centerIn: parent
                                text: "\u{F051F}"           // nf-md-timer_sand
                                color: Qt.rgba(1, 1, 1, 0.27)
                                font { family: Theme.barFont; pixelSize: 20 }
                            }
                        }
                    }

                    Rectangle {             // the one in use: a white dot
                        visible: cell.isActive && !Theme.neo
                        anchors { top: parent.top; right: parent.right; margins: 7 }
                        width: 9; height: 9; radius: Theme.r(4.5)
                        color: "#ffffff"
                    }

                    scale: tap.pressed ? 1.04 : 1.0
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                }

                TapHandler {
                    id: tap
                    // neo: the one in use again = back to its own pattern
                    onTapped: if (cell.fileName !== "") Status.setWallpaper(Theme.neo && cell.isActive ? "" : cell.fileName)
                }
            }
        }
    }
}
