import QtQuick
import QtQuick.Layouts

import QGroundControl
import QGroundControl.Controls
import QGroundControl.FlyView
import QGroundControl.FlightMap
import FoxFour.Widgets
ColumnLayout {
    spacing: ScreenTools.defaultFontPixelHeight / 2

    TerrainProgress {
        Layout.fillWidth: true
    }

    // We use a Loader to load the photoVideoControlComponent only when we have an active vehicle and a camera manager.
    // This make it easier to implement PhotoVideoControl without having to check for the mavlink camera
    // to be null all over the place
    Loader {
        id:                 photoVideoControlLoader
        Layout.alignment:   Qt.AlignRight
        sourceComponent:    globals.activeVehicle && globals.activeVehicle.cameraManager ? photoVideoControlComponent : undefined

        property real rightEdgeCenterInset: visible ? parent.width - x : 0

        Component {
            id: photoVideoControlComponent

            ColumnLayout {
                spacing: ScreenTools.smallFontPixelWidth
                PhotoVideoControl {
                    Layout.fillWidth: true
                    id: videoControl
                }

                Rectangle {
                    color: Qt.rgba(qgcPal.window.r, qgcPal.window.g, qgcPal.window.b, 0.5)
                    radius: _margins
                    property real   _margins:                   ScreenTools.defaultFontPixelHeight / 2
                    visible: !!_activeVehicle && _activeVehicle.vehicleLinkManager.linkNames.length > 1
                    Layout.fillWidth: true
                    implicitHeight: linkSegment.implicitHeight + ScreenTools.defaultFontPixelWidth * 2
                    implicitWidth: linkSegment.implicitWidth + ScreenTools.defaultFontPixelWidth * 2
                    ColumnLayout {
                        id: linkSegment
                        anchors.fill:parent
                        anchors.margins: ScreenTools.defaultFontPixelWidth

                        spacing: 0

                        QGCLabel {
                            Layout.alignment: Qt.AlignHCenter
                            text: qsTr("Primary link")
                        }
                        QGCComboBox {
                            id: primaryLinkCombo
                            Layout.fillWidth: true
                            alternateText: _primaryLinkName

                            property var    _rgLinkNames:     _activeVehicle ? _activeVehicle.vehicleLinkManager.linkNames : []
                            property var    _rgLinkStatus:    _activeVehicle ? _activeVehicle.vehicleLinkManager.linkStatuses : []
                            property string _primaryLinkName: _activeVehicle ? _activeVehicle.vehicleLinkManager.primaryLinkName : ""
                            function updateComboModel() {
                                let linkModel = []
                                let widest = 0
                                for (let i = 0; i < _rgLinkNames.length; i++) {
                                    const status = _rgLinkStatus[i] || ""
                                    const label = _rgLinkNames[i] + (status === "" ? "" : " " + status)
                                    linkModel.push(label)
                                }
                                model = linkModel
                                currentIndex = -1
                            }

                            Component.onCompleted:  updateComboModel()
                            on_RgLinkNamesChanged:  updateComboModel()
                            on_RgLinkStatusChanged: updateComboModel()

                            onActivated: (index) => {
                                             _activeVehicle.vehicleLinkManager.primaryLinkName = _rgLinkNames[index]
                                             currentIndex = -1
                                             mainWindow.closeIndicatorDrawer()
                                         }
                        }
                    }
                }

                CustomButtonsList {
                    Layout.fillWidth: true
                }
            }
        }
    }
}
