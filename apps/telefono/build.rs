use cxx_qt_build::{CxxQtBuilder, QmlFile, QmlModule};

fn main() {
    let pages = [
        "Phone", "Recents", "Keypad", "People", "InCall", "RoundButton",
        "Messages", "Threads", "Chat", "NewMessage", "Toast", "Avatar", "Sym", "T",
    ];
    let mut files: Vec<QmlFile> = pages.iter().map(|p| QmlFile::from(format!("qml/{p}.qml"))).collect();
    files.push(QmlFile::from("qml/Theme.qml").singleton(true));
    files.push(QmlFile::from("qml/Fmt.qml").singleton(true));
    CxxQtBuilder::new_qml_module(QmlModule::new("Telefono").qml_files(files))
        .qt_module("Quick")
        .files(["src/ui.rs"])
        .build();
}
