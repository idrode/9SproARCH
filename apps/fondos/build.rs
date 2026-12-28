use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

fn main() {
    CxxQtBuilder::new_qml_module(QmlModule::new("Fondos").qml_files([
        QmlFile::from("qml/Main.qml"),
        QmlFile::from("qml/PickPage.qml"),
        QmlFile::from("qml/FramePage.qml"),
        QmlFile::from("qml/EditPage.qml"),
        QmlFile::from("qml/LockTools.qml"),
        QmlFile::from("qml/ViewTool.qml"),
        QmlFile::from("qml/LiveView.qml"),
        QmlFile::from("qml/WhereSheet.qml"),
        QmlFile::from("qml/IconPage.qml"),
        QmlFile::from("qml/Bar.qml"),
        QmlFile::from("qml/Fingers.qml"),
        QmlFile::from("qml/Pill.qml"),
        QmlFile::from("qml/Sym.qml"),
        QmlFile::from("qml/T.qml"),
        QmlFile::from("qml/Theme.qml").singleton(true),
    ]))
    .qt_module("Quick")
    .files(["src/editor.rs", "src/lockitem.rs"])
    .build();
}
