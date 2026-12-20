use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

fn main() {
    CxxQtBuilder::new_qml_module(QmlModule::new("Contactos").qml_files([
        QmlFile::from("qml/Main.qml"),
        QmlFile::from("qml/ListPage.qml"),
        QmlFile::from("qml/DetailPage.qml"),
        QmlFile::from("qml/EditPage.qml"),
        QmlFile::from("qml/Avatar.qml"),
        QmlFile::from("qml/PhotoPicker.qml"),
        QmlFile::from("qml/PhotoCrop.qml"),
        QmlFile::from("qml/Sym.qml"),
        QmlFile::from("qml/T.qml"),
        QmlFile::from("qml/Theme.qml").singleton(true),
    ]))
    .qt_module("Quick")
    .files(["src/book.rs"])
    .build();
}
