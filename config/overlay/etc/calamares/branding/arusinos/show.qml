import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation {
    id: presentation
    Slide {
        Text {
            anchors.centerIn: parent
            color: "#e8ecef"
            font.pixelSize: 22
            horizontalAlignment: Text.AlignHCenter
            text: "ArusinOS.\n\ntiga proyek, satu arus.\nArusin Browser, KursorinAI,\nArusin Drop, dan Arusin Notes."
        }
    }
    Slide {
        Text {
            anchors.centerIn: parent
            color: "#e8ecef"
            font.pixelSize: 22
            horizontalAlignment: Text.AlignHCenter
            text: "Arusin Drop\n\nkirim file antar perangkat lewat wifi lokal,\nbluetooth buat menemukan perangkat di sekitar."
        }
    }
    Slide {
        Text {
            anchors.centerIn: parent
            color: "#e8ecef"
            font.pixelSize: 22
            horizontalAlignment: Text.AlignHCenter
            text: "Arusin Notes\n\ncatatan yang sinkron pakai akun google,\nsama di pc, hp, dan ArusinOS."
        }
    }
    Timer {
        interval: 6000
        running: true
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }
}
