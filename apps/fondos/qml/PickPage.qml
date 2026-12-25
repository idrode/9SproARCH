// The first page: the wallpapers there are (a mark on those with layers in
// front of the clock) and the phone's pictures. A wallpaper opens as it is;
// any other picture is framed first.
import QtQuick
import QtQuick.Controls.Basic
import QtCore
import Qt.labs.folderlistmodel
import Fondos

Item {
    id: page
    property int saved: 0                      // bumped after saving: the marks again

    readonly property string home: StandardPaths.writableLocation(StandardPaths.HomeLocation).toString()
    readonly property var places: [
        { name: "Fondos", url: Editor.folder() },
        { name: "Imágenes", url: StandardPaths.writableLocation(StandardPaths.PicturesLocation).toString() },
        { name: "Cámara", url: home + "/Videos/Cámara" },
        { name: "Descargas", url: StandardPaths.writableLocation(StandardPaths.DownloadLocation).toString() },
        { name: "Inicio", url: home },
    ]
    property int place: 0
    property string root: places[0].url        // the place's folder: "up" stops here
    function go(i) { place = i; root = places[i].url; files.folder = root }

    Rectangle { anchors.fill: parent; color: Theme.bg }

    FolderListModel {
        id: files
        folder: page.root
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.gif", "*.bmp"]
        caseSensitive: false
        showDirs: true
        showDirsFirst: true
        showHidden: false
        showDotAndDotDot: false
        sortField: FolderListModel.Time
    }
    readonly property bool deeper: files.folder.toString() !== root
    function up() { if (!deeper) return false; files.folder = files.parentFolder; return true }

    // top bar: back (up a folder first), title
    Item {
        id: bar
        width: parent.width; height: 76
        Rectangle {
            visible: page.deeper
            x: 12; y: 14; width: 48; height: 48; radius: 24
            color: backTap.pressed ? Theme.cardPress : Theme.card
            Sym { anchors.centerIn: parent; text: "arrow_back" }
            MouseArea {
                id: backTap; anchors.fill: parent
                onClicked: page.up()
            }
        }
        T {
            anchors { left: parent.left; leftMargin: page.deeper ? 76 : 20; right: parent.right; rightMargin: 16 }
            y: 14; height: 48
            text: page.deeper ? decodeURIComponent(files.folder.toString().split("/").pop()) : "Fondos"
            elide: Text.ElideMiddle
            font.pixelSize: page.deeper ? 18 : 24; font.weight: Font.DemiBold
        }
    }
    // places
    ListView {
        id: chips
        anchors { top: bar.bottom; left: parent.left; right: parent.right }
        height: 44
        orientation: ListView.Horizontal
        leftMargin: 16; rightMargin: 16; spacing: 8
        model: page.places
        delegate: Rectangle {
            required property var modelData
            required property int index
            readonly property bool on: index === page.place
            width: chipText.implicitWidth + 32; height: 40; radius: 20
            color: on ? Theme.accent : (chipTap.pressed ? Theme.cardPress : Theme.card)
            T { id: chipText; anchors.centerIn: parent; text: modelData.name; font.pixelSize: 14; color: parent.on ? Theme.accentInk : Theme.fg }
            MouseArea { id: chipTap; anchors.fill: parent; onClicked: page.go(index) }
        }
    }

    GridView {
        id: grid
        anchors { top: chips.bottom; topMargin: 12; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 8; rightMargin: 8 }
        clip: true
        cellWidth: Math.floor(width / 3); cellHeight: Math.round(cellWidth * (page.place === 0 ? 1.9 : 1))
        model: files
        boundsBehavior: Flickable.DragOverBounds
        delegate: Item {
            id: cell
            required property string fileName
            required property url fileUrl
            required property bool fileIsDir
            width: grid.cellWidth; height: grid.cellHeight
            Rectangle {
                anchors { fill: parent; margins: 3 }
                radius: 12
                color: Theme.card
                clip: true
                scale: cellTap.pressed ? 0.95 : 1
                Behavior on scale { NumberAnimation { duration: 100 } }
                Image {
                    anchors.fill: parent
                    visible: !cell.fileIsDir
                    source: cell.fileIsDir ? "" : cell.fileUrl
                    asynchronous: true
                    autoTransform: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(grid.cellWidth * 2, 0)
                }
                Rectangle {
                    visible: page.place === 0 && !cell.fileIsDir && (page.saved, Editor.has_layers(cell.fileName))
                    anchors { right: parent.right; top: parent.top; margins: 8 }
                    width: 30; height: 30; radius: 15; color: Theme.accent
                    Sym { anchors.centerIn: parent; text: "layers"; font.pixelSize: 19; color: Theme.accentInk }
                }
                Rectangle {                    // a lock screen of its own
                    visible: page.place === 0 && !cell.fileIsDir && (page.saved, Editor.has_style(cell.fileName))
                    anchors { left: parent.left; top: parent.top; margins: 8 }
                    width: 30; height: 30; radius: 15; color: Theme.accent
                    Sym { anchors.centerIn: parent; text: "lock_clock"; font.pixelSize: 19; color: Theme.accentInk }
                }
                Rectangle {                    // its size
                    visible: !cell.fileIsDir && sizeText.text !== ""
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 24; color: "#99000000"
                    T { id: sizeText; anchors.centerIn: parent; font.pixelSize: 11; text: cell.fileIsDir ? "" : Editor.info(cell.fileUrl) }
                }
                Column {
                    visible: cell.fileIsDir
                    anchors.centerIn: parent
                    width: parent.width - 16
                    spacing: 6
                    Sym { anchors.horizontalCenter: parent.horizontalCenter; text: "folder"; filled: true; color: Theme.accent; font.pixelSize: 40 }
                    T {
                        width: parent.width; horizontalAlignment: Text.AlignHCenter
                        text: cell.fileName; font.pixelSize: 12; elide: Text.ElideMiddle
                    }
                }
            }
            MouseArea {
                id: cellTap; anchors.fill: parent
                onClicked: cell.fileIsDir ? files.folder = cell.fileUrl : page.place === 0 ? win.edit(cell.fileUrl) : win.frame(cell.fileUrl)
            }
        }
    }
    T {
        anchors.centerIn: grid
        visible: files.status === FolderListModel.Ready && files.count === 0
        text: "No hay fotos aquí"
        color: Theme.fgDim
    }
}
